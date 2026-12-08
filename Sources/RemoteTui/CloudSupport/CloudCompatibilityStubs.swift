import AppKit
import Foundation

/// Cloud business launchers are gone with the Cloud product (Issue #166).
/// Shared chrome still announces their lifecycle, so the entry points stay as
/// no-ops; removing the call sites is follow-up work.
final class CloudVMActionLauncher {
    static let shared = CloudVMActionLauncher()

    nonisolated static var hiddenOutputPlaceholder: String {
        String(
            localized: "command.cloudVM.failed.details.hidden",
            defaultValue: "Additional technical details are available in logs."
        )
    }

    nonisolated static func sanitizedCloudVMStartOutput(_ output: String) -> String {
        output
    }

    func terminateAll() {}

    func cancelAllForAuthTransition() {}
}

/// Machine creation is removed; closing workspaces must still be able to ask
/// it to drop any presentation-scoped operations.
@MainActor
final class MachineCreateCoordinator {
    static let shared = MachineCreateCoordinator()

    func cancelOperations(forPresentationWorkspace id: UUID) {}

    func cancelOperations(forPresentationWorkspaces ids: Set<UUID>) {}

    func cancelAllForAuthTransition(cleanupCreatedMachines: Bool) {}
}

extension AppDelegate {
    /// The Cloud team picker UI is removed; auth/team plumbing stays for now.
    @discardableResult
    func openCloudTeamPicker(preferredWindow: NSWindow? = nil, debugSource: String) -> Bool {
        false
    }

    @discardableResult
    func openCloudTeamInvite(preferredWindow: NSWindow? = nil, debugSource: String) -> Bool {
        false
    }
}
