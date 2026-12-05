#!/usr/bin/env python3
"""Issue #156: unit-tests 耗时汇总脚本的输出。

输入是 `xcodebuild test` 的原始日志（workflow 里已经从测试 step 留存到
`/tmp/cmux-tests-raw.log`），输出是一段 Markdown，直接追加进 job summary。
断言只覆盖对外可观察行为：退出码、输出里出现的三段耗时与用例数。

运行：python3 scripts/tests/test_summarize_unit_tests.py
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "ci" / "summarize_unit_tests.py"

SAMPLE_LOG = """\
2026-12-05T05:48:39.000Z Start
2026-12-05T07:44:30.290Z Test Suite 'Selected tests' started at 2026-12-05 07:44:30.290.
2026-12-05T07:49:35.000Z \t Executed 3236 tests, with 27 tests skipped and 0 failures (0 unexpected) in 297.048 (304.822) seconds
2026-12-05T07:49:38.000Z \u25c7 Test run started.
2026-12-05T08:25:29.000Z \u2714 Test run with 9454 tests in 1072 suites passed after 2150.875 seconds.
"""


def run_summary(log_text: str):
    with tempfile.TemporaryDirectory() as tmp:
        log = Path(tmp) / "raw.log"
        log.write_text(log_text, encoding="utf-8")
        out = Path(tmp) / "summary.md"
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "--log", str(log), "--out", str(out)],
            capture_output=True,
            text=True,
        )
        summary = out.read_text(encoding="utf-8") if out.exists() else ""
        return result, summary


class SummarizeUnitTestsTests(unittest.TestCase):
    def test_reports_build_xctest_and_swift_testing(self) -> None:
        result, summary = run_summary(SAMPLE_LOG)
        self.assertEqual(result.returncode, 0, result.stderr)
        lowered = summary.lower()
        self.assertIn("构建", summary)
        self.assertIn("xctest", lowered)
        self.assertIn("swift testing", lowered)
        # 构建耗时 = 首行到 XCTest 启动：05:48:39 -> 07:44:30 约 115 分钟
        self.assertTrue("115" in summary or "6951" in summary,
                        "输出里应有构建耗时（分钟或秒）")
        # XCTest / Swift Testing 的秒数与用例数来自日志本身
        self.assertIn("297", summary)
        self.assertIn("2150", summary)
        self.assertIn("3236", summary)
        self.assertIn("9454", summary)

    def test_missing_log_fails_loudly(self) -> None:
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "--log", "/nonexistent/cmux-tests.log"],
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(result.returncode, 0, "日志不存在时必须大声失败，不能输出空 summary")


if __name__ == "__main__":
    unittest.main()
