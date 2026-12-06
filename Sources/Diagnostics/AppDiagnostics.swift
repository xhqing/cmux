import CMUXMobileCore
import Foundation
import OSLog

/// App-owned diagnostics ring shared by terminal work measurement, geometry
/// diagnostics, and the Sentry breadcrumb bridge.
final class AppDiagnostics {
    /// Remains readable off the main actor when a stalled UI needs diagnostics.
    nonisolated static let log = DiagnosticLog(
        buildStamp: DiagnosticReport.buildStamp(infoDictionary: Bundle.main.infoDictionary),
        role: .macHost
    )

    nonisolated static let logger = Logger(
        subsystem: "dev.cmux",
        category: "app-diagnostics"
    )

    private init() {}
}
