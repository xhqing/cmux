#!/usr/bin/env python3
"""Issue #156: unit-tests 的 Debug 构建缓存与耗时基线必须留在 workflow 里。

这里断言的是 workflow 的**对外可观察配置**：
- checkout 之后、跑测试之前恢复 `/tmp/cmux-build`，跑完之后保存；
- 缓存 key 按 Xcode 版本与 `Package.resolved` 隔离（跨编译器版本复用会污染增量构建）；
- 每轮把 DerivedData 体积与分段耗时写进 job summary，异常慢能被看见；
- 这个 workflow 断言本身接进了 PR 门禁。

不锁定 step 名称与具体文案，只锁「配置存在且顺序正确」——实现可以重构，
但缓存与基线不能被静默删掉。

运行：python3 scripts/tests/test_unit_tests_workflow_cache.py
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UNIT_WORKFLOW = ROOT / ".github" / "workflows" / "unit-tests.yml"
PR_WORKFLOW = ROOT / ".github" / "workflows" / "pr-checks.yml"

TEST_STEP = "- name: 运行 cmuxTests"


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


class UnitTestsWorkflowCacheTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.workflow = read(UNIT_WORKFLOW)

    def test_restore_step_exists_before_the_test_step(self) -> None:
        self.assertIn("actions/cache/restore", self.workflow, "缺少缓存恢复 step")
        restore = self.workflow.index("actions/cache/restore")
        test_step = self.workflow.index(TEST_STEP)
        self.assertLess(restore, test_step, "缓存必须在运行 cmuxTests 之前恢复")

    def test_save_step_exists_after_the_test_step(self) -> None:
        self.assertIn("actions/cache/save", self.workflow, "缺少缓存保存 step")
        save = self.workflow.index("actions/cache/save")
        test_step = self.workflow.index(TEST_STEP)
        self.assertGreater(save, test_step, "缓存保存必须在运行 cmuxTests 之后")

    def test_cache_covers_the_derived_data_path(self) -> None:
        self.assertIn("/tmp/cmux-build", self.workflow, "缓存必须指向 DerivedData 路径")

    def test_cache_key_is_isolated_by_toolchain_and_resolved_packages(self) -> None:
        key_lines = [
            line for line in self.workflow.splitlines()
            if re.search(r"\bkey\s*:", line)
        ]
        self.assertTrue(key_lines, "workflow 里必须写出缓存 key")
        joined = "\n".join(key_lines)
        self.assertRegex(joined, r"(?i)xcode", "缓存 key 必须包含 Xcode 版本标识")
        self.assertIn("Package.resolved", joined, "缓存 key 必须包含 Package.resolved 的 hash")

    def test_save_key_rolls_forward_each_run(self) -> None:
        save_idx = self.workflow.index("actions/cache/save")
        tail = self.workflow[save_idx:]
        next_step = tail.find("\n      - name:", 1)
        save_block = tail if next_step == -1 else tail[:next_step]
        self.assertIn("github.run_id", save_block, "save key 必须带 run id，否则同一 key 只写一次")

    def test_job_summary_receives_timings_and_size(self) -> None:
        lines = self.workflow.splitlines()
        idxs = [i for i, line in enumerate(lines) if "GITHUB_STEP_SUMMARY" in line]
        self.assertTrue(idxs, "必须把基线写进 job summary")
        window = "\n".join(
            "\n".join(lines[max(0, i - 40): i + 40]) for i in idxs
        )
        self.assertIn("du -sh", window, "summary 必须记录 DerivedData 体积")
        lowered = window.lower()
        self.assertTrue(
            "summarize_unit_tests.py" in window
            or ("xctest" in lowered and "swift testing" in lowered),
            "summary 必须记录分阶段耗时（汇总脚本或内联）",
        )

    def test_llbuild_compares_contents_instead_of_mtimes(self) -> None:
        # 跨 runner 恢复 DerivedData 时，源文件 mtime 不可复现；mtime 比对会把
        # 整个工程重编（本仓库实测 12,838 vs 12,313 行）。项目里 app-host 测试
        # 产物早就用 checksum-only 解决过同一问题（scripts/ci/
        # compile-app-host-test-product.sh，run 36022099083：1,616 个文件只差
        # mtime 也被重编），unit-tests 这条通道也必须开同一模式。
        self.assertIn(
            "XCBUILD_FILE_SYSTEM_MODE: checksum-only",
            self.workflow,
            "llbuild 必须按内容而不是 mtime 判断输入变化，否则缓存恢复后仍全量重编",
        )

    def test_pr_gate_runs_this_guard(self) -> None:
        pr = read(PR_WORKFLOW)
        self.assertIn("test_unit_tests_workflow_cache.py", pr,
                      "workflow 缓存断言必须接进 PR 门禁，否则被改掉也没人发现")


if __name__ == "__main__":
    unittest.main()
