#!/usr/bin/env python3
"""Write one unit-tests run's phase timings as Markdown into the job summary.

Why this exists (Issue #156): the tag-triggered `unit-tests` job took 82
minutes at r32 and 160 minutes at r33 with the same target set and the same
test counts -- the slowdown was runner performance, not more work, and nobody
saw it until someone dug through the logs afterwards. The workflow now writes
the three phases into `$GITHUB_STEP_SUMMARY` every run, so an abnormal run is
visible on the run page instead of six log clicks deep.

Sources, all from the raw `xcodebuild test` log the test step already keeps at
`/tmp/cmux-tests-raw.log` (GitHub prefixes every log line with an ISO-8601 UTC
timestamp):

  * build: first timestamped line -> `Test Suite 'Selected tests' started at`.
    That is wall clock from step start to the first test actually running, so a
    cold build and a cache hit are directly comparable.
  * XCTest: `Executed N tests, with M tests skipped and K failures ... in S (`.
    The last such line is the run total; per-suite lines come earlier.
  * Swift Testing: `Test run with N tests in M suites passed after S seconds`.

A missing phase prints 未找到 instead of failing: a truncated log must still
produce a usable summary, and a summary is never a test signal.

Usage:
    summarize_unit_tests.py --log raw.log [--out summary.md]

Exit codes: 0 = a summary was written (even with phases missing);
            1 = the log is missing or unreadable.
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import sys
from pathlib import Path

# Every GitHub Actions log line starts with `2026-12-05T05:48:39.1234567Z `.
ISO_PREFIX = re.compile(r"^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z)")
SELECTED_TESTS_STARTED = "Test Suite 'Selected tests' started at"
XCTEST_TOTAL = re.compile(
    r"Executed (\d+) tests?, with (\d+) tests? skipped and (\d+) failures?.*? in ([\d.]+) \("
)
SWIFT_TESTING_TOTAL = re.compile(
    r"Test run with (\d+) tests in (\d+) suites (?:passed|failed) after ([\d.]+) seconds"
)


def parse_timestamp(value: str) -> dt.datetime:
    return dt.datetime.fromisoformat(value.replace("Z", "+00:00"))


def first_timestamp(lines: list[str]) -> tuple[str, dt.datetime] | None:
    for line in lines:
        match = ISO_PREFIX.match(line)
        if match:
            return match.group(1), parse_timestamp(match.group(1))
    return None


def selected_tests_start(lines: list[str]) -> tuple[str, dt.datetime] | None:
    """The build phase ends where the top-level selected-tests suite starts."""
    for line in lines:
        if SELECTED_TESTS_STARTED not in line:
            continue
        match = ISO_PREFIX.search(line)
        if match:
            return match.group(1), parse_timestamp(match.group(1))
    return None


def last_match(pattern: re.Pattern[str], lines: list[str]) -> re.Match[str] | None:
    """The last match is the run total; earlier ones are per-suite subtotals."""
    found: re.Match[str] | None = None
    for line in lines:
        match = pattern.search(line)
        if match:
            found = match
    return found


def format_span(seconds: float) -> str:
    return f"{seconds:.1f} 秒（{seconds / 60:.1f} 分钟）"


def render(lines: list[str]) -> str:
    out = ["### unit-tests 分段耗时（Issue #156）", ""]
    out.append("| 分段 | 耗时 | 用例数 | 备注 |")
    out.append("|---|---|---|---|")

    run_start = first_timestamp(lines)
    tests_start = selected_tests_start(lines)
    if run_start and tests_start:
        seconds = (tests_start[1] - run_start[1]).total_seconds()
        out.append(
            f"| 构建 | {format_span(seconds)} | — | "
            "首个日志时间戳 → `Test Suite 'Selected tests' started` |"
        )
    else:
        out.append("| 构建 | 未找到 | — | 日志里没有可解析的时间戳或测试启动行 |")

    xctest = last_match(XCTEST_TOTAL, lines)
    if xctest:
        executed, skipped, failures, seconds = xctest.groups()
        out.append(
            f"| XCTest | {format_span(float(seconds))} | {executed} | "
            f"skipped {skipped} / 失败 {failures} |"
        )
    else:
        out.append("| XCTest | 未找到 | 未找到 | 日志里没有 `Executed ... tests` 汇总行 |")

    swift = last_match(SWIFT_TESTING_TOTAL, lines)
    if swift:
        executed, suites, seconds = swift.groups()
        out.append(
            f"| Swift Testing | {format_span(float(seconds))} | {executed} | "
            f"{suites} 个套件 |"
        )
    else:
        out.append("| Swift Testing | 未找到 | 未找到 | 日志里没有 `Test run with ...` 行 |")

    out.append("")
    if run_start and tests_start:
        out.append(
            f"- 构建起点 `{run_start[0]}` → 测试起点 `{tests_start[0]}`"
        )
    out.append(
        "- 缓存只影响速度、不影响断言（Issue #156）：任何「因为恢复缓存而变绿」"
        "都按假绿处理，红了照旧按上面的分段耗时判断是慢还是坏。"
    )
    return "\n".join(out) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Summarize unit-tests phase timings.")
    parser.add_argument("--log", required=True, help="xcodebuild test 的原始日志")
    parser.add_argument("--out", help="写到哪里（默认 stdout）")
    args = parser.parse_args(argv)

    log_path = Path(args.log)
    try:
        # 日志里有 ◇ / ✔ 等符号，历史上也被截断过；坏字节不该让汇总崩掉。
        text = log_path.read_text(encoding="utf-8", errors="replace")
    except OSError as error:
        print(f"summarize_unit_tests: 读不到日志 {log_path}：{error}", file=sys.stderr)
        return 1

    summary = render(text.splitlines())
    if args.out:
        Path(args.out).write_text(summary, encoding="utf-8")
    else:
        sys.stdout.write(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
