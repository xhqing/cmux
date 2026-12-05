import Foundation

/// What the window titlebar's leading drag icon (the proxy icon) represents.
///
/// The icon follows the focused surface instead of always showing a folder: a
/// file-backed surface (Markdown viewer, file preview) stands for the document
/// it shows, any other surface draws its own glyph (a terminal shows the
/// terminal icon, not a folder) while still standing for the workspace
/// directory. Keeping the choice in one value means the glyph, the drag
/// payload, and the right-click path menu can never disagree.
public enum TitlebarProxyTarget: Equatable, Sendable {
    /// Surfaces with no icon of their own keep the folder icon.
    case directory(String)
    /// The file a Markdown viewer or file preview shows.
    case file(String)
    /// A surface that reports its own SF Symbol (terminal running `hc`, browser,
    /// …): the glyph follows the surface, the drag payload stays the directory.
    case surface(directory: String, icon: String)

    /// Path handed to the drag pasteboard when the icon is dragged out.
    public var path: String {
        switch self {
        case let .directory(path), let .file(path):
            return path
        case let .surface(directory, _):
            return directory
        }
    }

    /// Folder whose ancestors the right-click path menu lists.
    ///
    /// Document windows list the folders that contain the document, so a file
    /// resolves to its parent folder. Every directory-backed surface (including
    /// `.surface`) lists the directory itself.
    public var menuDirectory: String {
        switch self {
        case let .directory(path):
            return path
        case let .file(path):
            return (path as NSString).deletingLastPathComponent
        case let .surface(directory, _):
            return directory
        }
    }

    /// Whether the dragged item is a folder.
    public var isDirectory: Bool {
        switch self {
        case .directory, .surface:
            return true
        case .file:
            return false
        }
    }

    /// SF Symbol the proxy icon draws, when the target asks for one of its own.
    ///
    /// Folder and document targets draw bitmap icons from Finder's own lookups
    /// and return `nil`.
    public var iconName: String? {
        guard case let .surface(_, icon) = self else { return nil }
        return icon
    }
}

extension TitlebarProxyTarget {
    /// Picks the proxy target for the current focus.
    ///
    /// - Parameters:
    ///   - focusedDirectory: The focused surface's directory, when it reports one.
    ///   - focusedFile: The file the focused surface shows, when it is file-backed.
    ///   - focusedSurfaceIcon: The SF Symbol the focused surface reports, when it
    ///     has one. Only used for directory-backed surfaces: a document always
    ///     keeps its document icon.
    /// - Returns: The focused file when there is one, otherwise the directory
    ///   (carrying the surface icon when the surface reports one), otherwise
    ///   `nil` so the titlebar draws no proxy icon.
    public static func resolve(
        focusedDirectory: String?,
        focusedFile: String?,
        focusedSurfaceIcon: String? = nil
    ) -> TitlebarProxyTarget? {
        if let file = normalized(focusedFile) {
            return .file(file)
        }
        if let directory = normalized(focusedDirectory) {
            if let icon = normalized(focusedSurfaceIcon) {
                return .surface(directory: directory, icon: icon)
            }
            return .directory(directory)
        }
        return nil
    }

    private static func normalized(_ path: String?) -> String? {
        guard let trimmed = path?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else {
            return nil
        }
        return trimmed
    }
}
