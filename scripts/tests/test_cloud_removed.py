#!/usr/bin/env python3
"""Issue #166: Cloud 功能移除后的静态边界（#101 第二组 A）。

断言：
- `Sources/Cloud` 与 7 个 Cloud 包不存在；
- Sources 里不再出现 Cloud 的核心类型 / 模块引用；
- **Remote（SSH/tmux）必须仍然在**；
- pbxproj 不再链接 Cloud 包。

只锁「确定该消失」的边界；装配点的具体写法可以再变。
运行：python3 scripts/tests/test_cloud_removed.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "Sources"
PACKAGES = ROOT / "Packages" / "macOS"
PBXPROJ = ROOT / "cmux.xcodeproj" / "project.pbxproj"

CLOUD_PACKAGES = [
    "CmuxCloud",
    "CmuxCloudMachines",
    "CmuxCloudTui",
    "CmuxCloudTunnelCore",
    "CmuxCloudBannerCore",
    "CmuxCloudImagePaste",
    "CmuxCloudResizeCore",
]

# 只属于 Cloud 的核心符号；出现在 Sources 里就说明删除不彻底。
FORBIDDEN_SYMBOLS = [
    "CloudMachinesViewModel",
    "CloudTreeModel",
    "CloudTuiManualMirrorSession",
    "CloudDesktopNavigationLifecycle",
]

REMOTE_KEEP = [
    SOURCES / "RemoteTmuxSessionMirror.swift",
    PACKAGES / "CmuxRemoteSession",
    PACKAGES / "CmuxRemoteWorkspace",
]


def swift_files(root: Path):
    return (p for p in root.rglob("*.swift") if p.is_file())


class CloudRemovedTests(unittest.TestCase):
    def test_sources_cloud_is_gone(self) -> None:
        self.assertFalse((SOURCES / "Cloud").exists(), "Sources/Cloud 应随 Cloud 功能删除")

    def test_cloud_packages_are_gone(self) -> None:
        for package in CLOUD_PACKAGES:
            self.assertFalse(
                (PACKAGES / package).exists(),
                f"Packages/macOS/{package} 应随 Cloud 功能删除",
            )

    def test_sources_no_longer_reference_cloud_core_symbols(self) -> None:
        hits: list[str] = []
        for path in swift_files(SOURCES):
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for symbol in FORBIDDEN_SYMBOLS:
                if symbol in text:
                    hits.append(f"{path.relative_to(ROOT)}: {symbol}")
        self.assertEqual(hits, [], "Sources 里仍有 Cloud 核心符号：\n" + "\n".join(hits))

    def test_remote_session_is_kept(self) -> None:
        for path in REMOTE_KEEP:
            self.assertTrue(
                path.exists(),
                f"{path.relative_to(ROOT)} 属于 Remote（SSH/tmux），必须保留",
            )

    def test_pbxproj_no_longer_links_cloud_packages(self) -> None:
        text = PBXPROJ.read_text(encoding="utf-8")
        for package in CLOUD_PACKAGES:
            self.assertNotIn(
                package,
                text,
                f"project.pbxproj 仍在链接 {package}，包删了引用必须一起清",
            )


if __name__ == "__main__":
    unittest.main()
