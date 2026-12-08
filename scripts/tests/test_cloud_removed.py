#!/usr/bin/env python3
"""Issue #166: Cloud 功能移除后的静态边界（#101 第二组 A，方案 B）。

方案 B：**保留 SSH-TUI**（`cmux ssh` 的 TUI 镜像 / 同会话重连能力），只删
Cloud 业务层。所以断言分三类：

- 删除：`Sources/Cloud`（业务层）、只服务 Cloud 业务的包
  （`CmuxCloudMachines` / `CmuxCloudBannerCore` / `CmuxCloudImagePaste` /
  `CmuxCloudResizeCore`）、Cloud 业务核心符号；
- 保留：`CmuxCloud` 与 `CmuxCloudTui`（SSH-TUI 依赖的 Link/Tunnel/PortForward/
  Display/Operations 类型），以及 Remote（SSH/tmux）；
- pbxproj 不再链接被删的包。

运行：python3 scripts/tests/test_cloud_removed.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "Sources"
PACKAGES = ROOT / "Packages" / "macOS"
PBXPROJ = ROOT / "cmux.xcodeproj" / "project.pbxproj"

# 只服务 Cloud 业务、随业务层一起删的包。
REMOVED_PACKAGES = [
    "CmuxCloudMachines",
    "CmuxCloudBannerCore",
    "CmuxCloudImagePaste",
    "CmuxCloudResizeCore",
]

# SSH-TUI 依赖、必须保留的包（方案 B）。
KEPT_PACKAGES = [
    "CmuxCloud",
    "CmuxCloudTui",
]

# 只属于 Cloud 业务层的核心符号；出现在 Sources 里就说明删除不彻底。
# 注意：`CloudTuiManualMirrorSession` 等 TUI 类型由 SSH 共用，不在此列。
FORBIDDEN_SYMBOLS = [
    "CloudMachinesViewModel",
    "CloudTreeModel",
    "CloudDesktopNavigationLifecycle",
]

REMOTE_KEEP = [
    SOURCES / "RemoteTmuxSessionMirror.swift",
    PACKAGES / "CmuxRemoteSession",
    PACKAGES / "CmuxRemoteWorkspace",
    SOURCES / "RemoteTui",
]


def swift_files(root: Path):
    return (p for p in root.rglob("*.swift") if p.is_file())


class CloudRemovedTests(unittest.TestCase):
    def test_sources_cloud_business_layer_is_gone(self) -> None:
        self.assertFalse(
            (SOURCES / "Cloud").exists(),
            "Sources/Cloud 业务层应随 Cloud 功能删除（SSH-TUI 类型在 CmuxCloud/CmuxCloudTui 包里保留）",
        )

    def test_cloud_business_packages_are_gone(self) -> None:
        for package in REMOVED_PACKAGES:
            self.assertFalse(
                (PACKAGES / package).exists(),
                f"Packages/macOS/{package} 只服务 Cloud 业务，应删除",
            )

    def test_ssh_tui_packages_are_kept(self) -> None:
        for package in KEPT_PACKAGES:
            self.assertTrue(
                (PACKAGES / package).exists(),
                f"Packages/macOS/{package} 被 SSH-TUI 依赖，必须保留",
            )

    def test_sources_no_longer_reference_cloud_business_symbols(self) -> None:
        hits: list[str] = []
        for path in swift_files(SOURCES):
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for symbol in FORBIDDEN_SYMBOLS:
                if symbol in text:
                    hits.append(f"{path.relative_to(ROOT)}: {symbol}")
        self.assertEqual(hits, [], "Sources 里仍有 Cloud 业务核心符号：\n" + "\n".join(hits))

    def test_remote_and_ssh_tui_are_kept(self) -> None:
        for path in REMOTE_KEEP:
            self.assertTrue(
                path.exists(),
                f"{path.relative_to(ROOT)} 属于 Remote / SSH-TUI，必须保留",
            )

    def test_pbxproj_no_longer_links_removed_packages(self) -> None:
        text = PBXPROJ.read_text(encoding="utf-8")
        for package in REMOVED_PACKAGES:
            self.assertNotIn(
                package,
                text,
                f"project.pbxproj 仍在链接 {package}，包删了引用必须一起清",
            )


if __name__ == "__main__":
    unittest.main()
