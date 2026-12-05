#!/usr/bin/env python3
"""Restore tracked files' mtimes so a restored DerivedData is really incremental.

Why this exists (Issue #156, PR #157 follow-up): the workflow now caches
`/tmp/cmux-build`, and the cache does restore (10 GB). Two dispatched runs
proved it buys almost nothing -- SwiftCompile compiled 12,838 lines against
12,313 lines on a cold run, seven minutes saved -- because `actions/checkout`
writes every source file with the checkout time as its mtime, which is newer
than the `.o` / `.swiftmodule` files inside the restored cache. xcodebuild then
concludes every source changed and rebuilds the whole project.

The fix is to give each file back the mtime of the commit that last touched it.
The mtime is then a property of the file's content history, not of when the
runner happened to write it, so an unchanged file stays older than its cached
object file and the incremental build actually reuses it.

Mechanics, deliberately one `git log` and a batch of `os.utime` calls:

  * `git log --format=%ct --name-only --no-renames HEAD` walks history newest
    first; a bare number is that commit's unix time, the lines after it are the
    files it touched. The first time a path appears is its last modification.
  * Submodules are stamped from their own `HEAD` commit time (`git -C <sub>
    log -1 --format=%ct`) for every file inside, `.git` excluded. A submodule
    pointer bump therefore looks like "the whole submodule changed" -- coarse,
    but never stale, which is the safe direction for a cache.
  * Untracked files are not in `git log`, so they keep their mtime; they are
    not what the incremental build keys on.
  * Not a git repository / git failure exits 2 with the reason on stderr. It
    must not degrade into "stamp everything with now", which would look like a
    success while silently disabling the cache's incremental value.

Note on checkout depth: the workflow checks out with `fetch-depth: 1`, so all
files currently collapse to the single available commit's time. That is still
older than the cached build products, so the incremental build works; with a
deeper history the granularity improves on its own, no code change needed.

Usage:
    restore_file_mtimes.py [--repo PATH]

Exit codes: 0 = mtimes restored; 2 = not a git work tree / git command failed.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

# unix 秒 10 位覆盖 2001-2286；用它区分「commit 时间戳行」与文件名行。
TIMESTAMP_MIN_DIGITS = 9


class GitFailure(RuntimeError):
    """git 调用失败；调用方转成退出码 2，绝不静默降级。"""


def git(repo: str, *args: str) -> str:
    proc = subprocess.run(
        ["git", "-C", repo, *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        detail = proc.stderr.strip() or proc.stdout.strip() or f"退出码 {proc.returncode}"
        raise GitFailure(f"git {' '.join(args)}：{detail}")
    return proc.stdout


def last_commit_times(repo: str) -> dict[str, int]:
    """每个被跟踪文件 → 最后一次修改它的 commit 的 unix 时间。"""
    # quotePath=false：非 ASCII 文件名不转义成 "\\346..."，否则 isfile 认不出来、被静默跳过。
    text = git(
        repo, "-c", "core.quotePath=false",
        "log", "--format=%ct", "--name-only", "--no-renames", "HEAD",
    )
    times: dict[str, int] = {}
    current: int | None = None
    for raw in text.splitlines():
        if not raw:
            continue
        if raw.isdigit() and len(raw) >= TIMESTAMP_MIN_DIGITS:
            current = int(raw)
            continue
        if current is None:
            continue
        # 第一次出现即最后一次修改（git log 从新到旧）。
        times.setdefault(raw, current)
    return times


def submodule_paths(repo: str) -> list[str]:
    """`git submodule status --recursive` 的路径列（相对仓库根）。"""
    proc = subprocess.run(
        ["git", "-C", repo, "submodule", "status", "--recursive"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        # 没有 .gitmodules 的正常仓库也可能报错；子模块是加分项，不因此失败。
        print(
            f"restore_file_mtimes: 读不到子模块清单，跳过子模块：{proc.stderr.strip()}",
            file=sys.stderr,
        )
        return []
    paths: list[str] = []
    for line in proc.stdout.splitlines():
        # 形如 " <sha> <path> (<describe>)" / "+<sha> <path>" / "-<sha> <path>"；
        # '-' = 未初始化，它目录里没有自己的 .git，不能拿去当独立仓库读。
        fields = line.split()
        if len(fields) < 2 or fields[0].startswith("-"):
            continue
        paths.append(fields[1])
    return paths


def submodule_commit_time(path: str) -> int:
    """子模块自己的 HEAD 时间；目录不是独立仓库（未初始化）时抛错。"""
    top = git(path, "rev-parse", "--show-toplevel").strip()
    if os.path.realpath(top) != os.path.realpath(path):
        # 未初始化的子模块目录是空的：git 会一路问上去、给出父仓库的答案。
        raise GitFailure("子模块未初始化（没有自己的 .git）")
    return int(git(path, "log", "-1", "--format=%ct").strip())


def stamp_tree(root: str, timestamp: int) -> int:
    """把 root 下所有文件与目录的 mtime 设成 timestamp（跳过 .git），返回文件数。

    topdown=False：先处理子项、最后处理目录本身，否则写子项会把目录 mtime 覆盖回现在。
    """
    stamped = 0
    for dirpath, dirnames, filenames in os.walk(root, topdown=False):
        dirnames[:] = [name for name in dirnames if name != ".git"]
        for name in filenames:
            if name == ".git":
                continue
            path = os.path.join(dirpath, name)
            try:
                if os.path.islink(path) or not os.path.isfile(path):
                    continue
                os.utime(path, (timestamp, timestamp))
                stamped += 1
            except OSError as error:
                print(f"restore_file_mtimes: 跳过 {path}：{error}", file=sys.stderr)
        try:
            os.utime(dirpath, (timestamp, timestamp))
        except OSError as error:
            print(f"restore_file_mtimes: 跳过目录 {dirpath}：{error}", file=sys.stderr)
    return stamped


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="按最后一次修改的 commit 时间还原被跟踪文件的 mtime。",
    )
    parser.add_argument("--repo", default=".", help="仓库路径（默认当前目录）")
    args = parser.parse_args(argv)

    repo = os.path.abspath(args.repo)
    started = time.monotonic()

    try:
        if not os.path.isdir(repo):
            raise GitFailure(f"{repo} 不是目录")
        inside = git(repo, "rev-parse", "--is-inside-work-tree").strip()
        if inside != "true":
            raise GitFailure(f"{repo} 不在 git 工作区内")
        times = last_commit_times(repo)
        submodules = submodule_paths(repo)
    except GitFailure as error:
        print(f"restore_file_mtimes: {error}", file=sys.stderr)
        return 2

    restored = 0
    for relative, timestamp in times.items():
        if any(part == ".git" for part in Path(relative).parts):
            continue
        path = os.path.join(repo, relative)
        if os.path.islink(path) or not os.path.isfile(path):
            # 子模块 gitlink、已删除的路径：交给下面的子模块处理 / 直接跳过。
            continue
        try:
            os.utime(path, (timestamp, timestamp))
            restored += 1
        except OSError as error:
            print(f"restore_file_mtimes: 跳过 {relative}：{error}", file=sys.stderr)

    stamped_submodules = 0
    for relative in submodules:
        path = os.path.join(repo, relative)
        if not os.path.isdir(path):
            continue
        try:
            timestamp = submodule_commit_time(path)
        except (GitFailure, ValueError) as error:
            print(f"restore_file_mtimes: 跳过子模块 {relative}：{error}", file=sys.stderr)
            continue
        restored += stamp_tree(path, timestamp)
        try:
            os.utime(path, (timestamp, timestamp))
        except OSError as error:
            print(f"restore_file_mtimes: 跳过子模块目录 {relative}：{error}", file=sys.stderr)
        stamped_submodules += 1

    elapsed = time.monotonic() - started
    print(
        f"restore_file_mtimes: 还原 {restored} 个文件 / "
        f"{len(times)} 条被跟踪路径 / {stamped_submodules} 个子模块，耗时 {elapsed:.2f} 秒"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
