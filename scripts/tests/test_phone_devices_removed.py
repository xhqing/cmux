#!/usr/bin/env python3
"""Issue #160: Phone 功能与 Devices 设备联动的移除边界。

这是 #101（移除 Cloud / Mobile / Devices / Auth）第一组的静态断言：
- `Sources/Mobile`、`Sources/Devices`、`CmuxMobileHost`、`CmuxPhonePush` 不存在；
- Cloud 目录里的 Phone / Presence 文件不存在；
- Sources 里不再出现这些功能独有的符号；
- Mobile / Phone 测试文件消失；
- **Remote（SSH/tmux）必须仍然在**；
- pbxproj 不再链接被删的包。

只锁「确定该消失」的边界，不锁实现细节——装配点的具体写法可以再变。
运行：python3 scripts/tests/test_phone_devices_removed.py
"""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "Sources"
PACKAGES = ROOT / "Packages" / "macOS"
TESTS_DIR = ROOT / "cmuxTests"
PBXPROJ = ROOT / "cmux.xcodeproj" / "project.pbxproj"

REMOVED_DIRS = [
    SOURCES / "Mobile",
    SOURCES / "Devices",
    PACKAGES / "CmuxMobileHost",
    PACKAGES / "CmuxPhonePush",
]

REMOVED_FILES = [
    SOURCES / "Cloud" / "PhonePushClient.swift",
    SOURCES / "Cloud" / "PhonePushPayload.swift",
    SOURCES / "Cloud" / "PhonePushIdentityPrewarm.swift",
    SOURCES / "Cloud" / "PhoneReplyInboxClient.swift",
    SOURCES / "Cloud" / "PhoneReplyInboxCoordinator.swift",
    SOURCES / "Cloud" / "PhoneForwardingMode.swift",
    SOURCES / "Cloud" / "PresenceHeartbeatClient.swift",
    SOURCES / "Cloud" / "PresenceSettings.swift",
    SOURCES / "Cloud" / "WorkspacePresenceController.swift",
    SOURCES / "Cloud" / "WorkspacePresencePolicy.swift",
    SOURCES / "Cloud" / "WorkspacePresenceScope+App.swift",
    SOURCES / "Cloud" / "DeviceRegistryClient.swift",
    SOURCES / "Cloud" / "MacPairedMacBackupPublisher.swift",
]

# 这些符号只属于 Phone / Devices 功能；它们出现在 Sources 里就说明删除不彻底。
FORBIDDEN_SYMBOLS = [
    "MobileHostService",
    "MobileStateSync",
    "MobilePairingPanel",
    "DeviceLinkRuntime",
    "DevicePresenceSubscriber",
]

# Remote（SSH/tmux）是保留功能，必须一直在。
REMOTE_KEEP = [
    SOURCES / "RemoteTmuxSessionMirror.swift",
    SOURCES / "RemoteTmuxController.swift",
    PACKAGES / "CmuxRemoteSession",
    PACKAGES / "CmuxRemoteWorkspace",
]


def swift_files(root: Path):
    return (p for p in root.rglob("*.swift") if p.is_file())


class PhoneDevicesRemovedTests(unittest.TestCase):
    def test_removed_directories_are_gone(self) -> None:
        for path in REMOVED_DIRS:
            self.assertFalse(
                path.exists(),
                f"{path.relative_to(ROOT)} 应随 Phone/Devices 功能一起删除",
            )

    def test_removed_cloud_files_are_gone(self) -> None:
        for path in REMOVED_FILES:
            self.assertFalse(
                path.exists(),
                f"{path.relative_to(ROOT)} 是 Phone/Presence 功能，必须删掉",
            )

    def test_sources_no_longer_reference_phone_symbols(self) -> None:
        hits: list[str] = []
        for path in swift_files(SOURCES):
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                continue
            for symbol in FORBIDDEN_SYMBOLS:
                if symbol in text:
                    hits.append(f"{path.relative_to(ROOT)}: {symbol}")
        self.assertEqual(hits, [], "Sources 里仍有 Phone/Devices 符号：\n" + "\n".join(hits))

    def test_mobile_and_phone_tests_are_gone(self) -> None:
        leftovers = [
            p.name for p in TESTS_DIR.glob("*.swift")
            if any(key in p.name.lower() for key in ("mobile", "phonepush"))
        ]
        self.assertEqual(leftovers, [], "Mobile / PhonePush 专用测试必须随功能删除")

    def test_remote_session_is_kept(self) -> None:
        for path in REMOTE_KEEP:
            self.assertTrue(
                path.exists(),
                f"{path.relative_to(ROOT)} 属于 Remote（SSH/tmux），必须保留",
            )

    def test_pbxproj_no_longer_links_removed_packages(self) -> None:
        text = PBXPROJ.read_text(encoding="utf-8")
        for package in ("CmuxMobileHost", "CmuxPhonePush"):
            self.assertNotIn(
                package,
                text,
                f"project.pbxproj 仍在链接 {package}，包删了引用必须一起清",
            )


if __name__ == "__main__":
    unittest.main()
