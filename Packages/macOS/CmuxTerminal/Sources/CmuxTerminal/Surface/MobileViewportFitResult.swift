public import AppKit
internal import CmuxTerminalCore
public import Foundation
public import GhosttyKit

// MARK: - Mobile viewport fitting

struct MobileViewportFitResult {
    let width: UInt32
    let height: UInt32
    let columns: Int
    let rows: Int
    let grantWidth: UInt32
    let grantHeight: UInt32
    let baseFont: Float
    let currentFont: Float
    let fontChanged: Bool

    static func passthrough(width: UInt32, height: UInt32) -> Self {
        .init(width: width, height: height, columns: 0, rows: 0, grantWidth: width, grantHeight: height, baseFont: 0, currentFont: 0, fontChanged: false)
    }

    static func passthrough(width: UInt32, height: UInt32, grantWidth: UInt32, grantHeight: UInt32) -> Self {
        .init(width: width, height: height, columns: 0, rows: 0, grantWidth: grantWidth, grantHeight: grantHeight, baseFont: 0, currentFont: 0, fontChanged: false)
    }

    static func grant(
        _ box: (width: UInt32, height: UInt32),
        columns: Int,
        rows: Int,
        baseFont: Float,
        currentFont: Float,
        fontChanged: Bool
    ) -> Self {
        .init(width: box.width, height: box.height, columns: columns, rows: rows, grantWidth: box.width, grantHeight: box.height, baseFont: baseFont, currentFont: currentFont, fontChanged: fontChanged)
    }

    static func fallback(
        width: UInt32,
        height: UInt32,
        columns: Int,
        rows: Int,
        grant: (width: UInt32, height: UInt32),
        baseFont: Float,
        currentFont: Float,
        fontChanged: Bool
    ) -> Self {
        .init(width: width, height: height, columns: columns, rows: rows, grantWidth: grant.width, grantHeight: grant.height, baseFont: baseFont, currentFont: currentFont, fontChanged: fontChanged)
    }
}
