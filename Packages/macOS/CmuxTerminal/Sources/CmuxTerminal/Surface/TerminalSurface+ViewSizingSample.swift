import Foundation

extension TerminalSurface {
    /// A sizing sample for the pane's own grid, reported by a manual mirror as
    /// its viewport so it can still grow a shared grid it does not own.
    ///
    /// Formerly lived in the Phone-only viewport-fit file (#160). With the
    /// mobile viewport cap gone, the sample is always the surface's natural
    /// grid — the pinned `assignedGrid` substitution no longer applies.
    ///
    /// - Returns: The sample, or `nil` without a live runtime surface.
    @MainActor
    public func viewSizingSample() -> TerminalSurfaceRawSizingSample? {
        rawSizingSample()
    }
}
