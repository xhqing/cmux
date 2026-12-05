import Testing

@testable import CmuxAppKitSupportUI

@Suite struct TitlebarProxyTargetTests {
    @Test func focusedFileWinsOverTheWorkspaceDirectory() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "/Users/me/Developer/notes",
            focusedFile: "/Users/me/Developer/notes/plan.md"
        )

        #expect(target == .file("/Users/me/Developer/notes/plan.md"))
        #expect(target?.path == "/Users/me/Developer/notes/plan.md")
        #expect(target?.menuDirectory == "/Users/me/Developer/notes")
        #expect(target?.isDirectory == false)
    }

    @Test func directoryFocusKeepsTheFolderTarget() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "/Users/me/Developer/notes",
            focusedFile: nil
        )

        #expect(target == .directory("/Users/me/Developer/notes"))
        #expect(target?.path == "/Users/me/Developer/notes")
        #expect(target?.menuDirectory == "/Users/me/Developer/notes")
        #expect(target?.isDirectory == true)
    }

    @Test func missingPathsCarveNoProxyIcon() {
        #expect(TitlebarProxyTarget.resolve(focusedDirectory: nil, focusedFile: nil) == nil)
    }

    @Test func blankPathsAreTreatedAsMissing() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "   ",
            focusedFile: "\n/"
        )

        #expect(target == .file("/"))
        #expect(target?.menuDirectory == "/")
        #expect(TitlebarProxyTarget.resolve(focusedDirectory: "", focusedFile: "  ") == nil)
    }

    @Test("文件目标的路径菜单列的是它所在的文件夹，不是文件本身")
    func fileMenuDirectoryIsTheParentFolder() {
        let target = TitlebarProxyTarget.file("/Users/me/notes/deep/plan.md")

        #expect(target.menuDirectory == "/Users/me/notes/deep")
        #expect(target.path == "/Users/me/notes/deep/plan.md")
    }

    @Test("聚焦终端等非文件表面时，图标改用该表面自己的图标，拖拽载荷仍是它所在的目录")
    func focusedSurfaceIconReplacesTheFolderIcon() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "/Users/me/Developer/project",
            focusedFile: nil,
            focusedSurfaceIcon: "terminal.fill"
        )

        #expect(target == .surface(directory: "/Users/me/Developer/project", icon: "terminal.fill"))
        #expect(target?.path == "/Users/me/Developer/project")
        #expect(target?.menuDirectory == "/Users/me/Developer/project")
        #expect(target?.isDirectory == true)
        #expect(target?.iconName == "terminal.fill")
    }

    @Test("聚焦文档时文档优先，表面图标不影响文件目标")
    func focusedFileWinsOverSurfaceIcon() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "/Users/me/Developer/notes",
            focusedFile: "/Users/me/Developer/notes/plan.md",
            focusedSurfaceIcon: "terminal.fill"
        )

        #expect(target == .file("/Users/me/Developer/notes/plan.md"))
        #expect(target?.iconName == nil)
    }

    @Test("表面图标是空白时仍是文件夹目标，不画空图标")
    func blankSurfaceIconFallsBackToTheFolder() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: "/Users/me/Developer/notes",
            focusedFile: nil,
            focusedSurfaceIcon: "  "
        )

        #expect(target == .directory("/Users/me/Developer/notes"))
        #expect(target?.iconName == nil)
    }

    @Test("没有聚焦目录时表面图标也不画图标")
    func surfaceIconWithoutDirectoryCarvesNoIcon() {
        let target = TitlebarProxyTarget.resolve(
            focusedDirectory: nil,
            focusedFile: nil,
            focusedSurfaceIcon: "terminal.fill"
        )

        #expect(target == nil)
    }
}
