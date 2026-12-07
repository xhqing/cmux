import Foundation
internal import GhosttyKit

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
        guard let sample = rawSizingSample() else { return nil }
        // A pinned manual-mirror grid reports its natural (uncapped) grid so the
        // mirror can still grow a shared grid it does not own. `assignedGrid` is
        // CloudTui's, not the Phone feature's, so this branch stays.
        guard assignedGrid != nil,
              lastUncappedPixelWidth > 0, lastUncappedPixelHeight > 0,
              let natural = naturalGridSize() else { return sample }
        return TerminalSurfaceRawSizingSample(
            columns: natural.columns,
            rows: natural.rows,
            cellWidthPx: sample.cellWidthPx,
            cellHeightPx: sample.cellHeightPx,
            surfaceWidthPx: Int(lastUncappedPixelWidth),
            surfaceHeightPx: Int(lastUncappedPixelHeight),
            viewBoundsPt: sample.viewBoundsPt,
            backingScale: sample.backingScale
        )
    }
}

extension TerminalSurface {
    /// The pane's own grid, ignoring any pinned `assignedGrid` substitution.
    ///
    /// Moved out of the Phone-only viewport-fit file (#160). The mobile
    /// viewport cap is gone, so this only needs the assigned-grid case: a
    /// mirror reports the natural grid of its uncapped pixel box.
    ///
    /// - Returns: The natural grid, or `nil` without a live runtime surface.
    @MainActor
    public func naturalGridSize() -> (columns: Int, rows: Int)? {
        guard let surface = liveSurfaceForGhosttyAccess(reason: "naturalGridSize") else { return nil }
        let size = ghostty_surface_size(surface)
        let liveColumns = max(Int(size.columns), 1)
        let liveRows = max(Int(size.rows), 1)
        guard assignedGrid != nil,
              lastUncappedPixelWidth > 0, lastUncappedPixelHeight > 0,
              size.cell_width_px > 0, size.cell_height_px > 0 else {
            return (liveColumns, liveRows)
        }
        let padWidth = max(0, Int(size.width_px) - liveColumns * Int(size.cell_width_px))
        let padHeight = max(0, Int(size.height_px) - liveRows * Int(size.cell_height_px))
        let cellWidth = Double(size.cell_width_px)
        let cellHeight = Double(size.cell_height_px)
        let columns = Int((Double(Int(lastUncappedPixelWidth) - padWidth) / cellWidth).rounded(.down))
        let rows = Int((Double(Int(lastUncappedPixelHeight) - padHeight) / cellHeight).rounded(.down))
        return (max(columns, 1), max(rows, 1))
    }
}
