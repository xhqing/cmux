#!/usr/bin/env python3
"""Issue #156: 恢复源文件 mtime，让缓存的 DerivedData 真正增量。

背景：`actions/checkout` 写出的源文件 mtime 是本次 checkout 时间，比缓存里
`.o` / `.swiftmodule` 的 mtime 新，xcodebuild 据此把整个工程重编一遍（实测两轮
dispatch：编译量 12,838 vs 12,313 行，缓存只省了 7 分钟）。

断言只覆盖对外可观察行为：脚本退出码、被跟踪文件的 mtime 是否等于「最后一次
修改该文件的 commit 时间」、未跟踪文件是否保持原样、非 git 目录是否大声失败。

运行：python3 scripts/tests/test_restore_file_mtimes.py
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "ci" / "restore_file_mtimes.py"

COMMIT_T1 = 1_000_000_000  # 2001-09-09
COMMIT_T2 = 1_100_000_000  # 2004-11-09


def run(cmd, cwd, env_overrides=None):
    env = dict(os.environ)
    if env_overrides:
        env.update(env_overrides)
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, env=env)


def git(cwd, *args, date=None):
    overrides = None
    if date is not None:
        stamp = f"@{date} +0000"
        overrides = {"GIT_AUTHOR_DATE": stamp, "GIT_COMMITTER_DATE": stamp}
    result = run(["git", *args], cwd, overrides)
    if result.returncode != 0:
        raise AssertionError(f"git {' '.join(args)} failed: {result.stderr}")
    return result


def make_repo(base: Path) -> Path:
    repo = base / "repo"
    repo.mkdir()
    git(repo, "init", "-q")
    git(repo, "config", "user.email", "tests@example.com")
    git(repo, "config", "user.name", "Tests")
    (repo / "a.txt").write_text("a1\n", encoding="utf-8")
    (repo / "b.txt").write_text("b1\n", encoding="utf-8")
    git(repo, "add", ".")
    git(repo, "commit", "-q", "-m", "c1", date=COMMIT_T1)
    (repo / "a.txt").write_text("a2\n", encoding="utf-8")
    git(repo, "add", "a.txt")
    git(repo, "commit", "-q", "-m", "c2", date=COMMIT_T2)
    return repo


class RestoreFileMtimesTests(unittest.TestCase):
    def test_sets_mtime_to_the_last_commit_that_touched_the_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = make_repo(Path(tmp))
            result = run([sys.executable, str(SCRIPT), "--repo", str(repo)], cwd=str(repo))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertAlmostEqual(
                os.stat(repo / "a.txt").st_mtime, COMMIT_T2, delta=2,
                msg="a.txt 最后一次修改在 c2，mtime 应等于 c2 的时间",
            )
            self.assertAlmostEqual(
                os.stat(repo / "b.txt").st_mtime, COMMIT_T1, delta=2,
                msg="b.txt 只在 c1 修改过，mtime 应等于 c1 的时间",
            )

    def test_is_idempotent(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = make_repo(Path(tmp))
            args = [sys.executable, str(SCRIPT), "--repo", str(repo)]
            self.assertEqual(run(args, cwd=str(repo)).returncode, 0)
            first = (os.stat(repo / "a.txt").st_mtime, os.stat(repo / "b.txt").st_mtime)
            self.assertEqual(run(args, cwd=str(repo)).returncode, 0)
            second = (os.stat(repo / "a.txt").st_mtime, os.stat(repo / "b.txt").st_mtime)
            self.assertEqual(first, second)

    def test_leaves_untracked_files_alone(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            repo = make_repo(Path(tmp))
            untracked = repo / "untracked.txt"
            untracked.write_text("keep me\n", encoding="utf-8")
            before = os.stat(untracked).st_mtime
            result = run([sys.executable, str(SCRIPT), "--repo", str(repo)], cwd=str(repo))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertAlmostEqual(os.stat(untracked).st_mtime, before, delta=1,
                                   msg="未跟踪文件不归脚本管，mtime 不能被改")

    def test_fails_outside_a_git_repository(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            result = run([sys.executable, str(SCRIPT), "--repo", tmp], cwd=tmp)
            self.assertNotEqual(result.returncode, 0,
                                "不是 git 仓库时必须大声失败，不能静默把文件设成当前时间")


if __name__ == "__main__":
    unittest.main()
