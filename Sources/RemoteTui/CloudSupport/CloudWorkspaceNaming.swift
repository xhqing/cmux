import CmuxSurfaceCatalogModel
import Foundation

/// Naming helpers for Cloud/SSH workspace creation, salvaged from the removed
/// Cloud tree so creation flows can still produce human titles and placeholders.
enum CloudWorkspaceNaming {
    /// The local workspace's title: the remote workspace's own name when it has
    /// one, otherwise the machine's friendly label.
    static func localWorkspaceTitle(hostName: String, group: SurfaceResourceGroup) -> String {
        group.localWorkspaceTitle(hostName: hostName)
    }

    /// The machine's friendly label, falling back to its raw provider id.
    static func resolvedMachineName(_ machine: SurfaceMachineID, snapshot: SurfaceCatalogSnapshot) -> String {
        if machine.isLocal { return String(localized: "cloudTree.machine.local", defaultValue: "This Mac") }
        let name = snapshot.machines.first(where: { $0.id == machine })?.name
        return name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? name! : machine.rawValue
    }

    /// Mirrors cmux-tui's `default_workspace_name`: one past the highest
    /// `workspace-N`. Nil when the machine has not reported its workspaces yet.
    static func predictedDefaultWorkspaceName(
        on machine: SurfaceMachineID,
        snapshot: SurfaceCatalogSnapshot,
        pendingCreations: Int = 0
    ) -> String? {
        let info = snapshot.machines.first { $0.id == machine }
        guard let info, info.remoteWorkspaces != nil else { return nil }
        return predictedDefaultWorkspaceName(
            existingNames: (info.remoteWorkspaces ?? []).map(\.name),
            pendingCreations: pendingCreations
        )
    }

    static func predictedDefaultWorkspaceName(existingNames: [String], pendingCreations: Int = 0) -> String {
        let highest = existingNames.compactMap { name -> Int? in
            guard name.hasPrefix("workspace-"),
                  let number = Int(name.dropFirst("workspace-".count)), number >= 0 else { return nil }
            return number
        }.max() ?? 0
        let (afterBase, baseOverflow) = max(highest, existingNames.count).addingReportingOverflow(1)
        let (next, pendingOverflow) = afterBase.addingReportingOverflow(max(pendingCreations, 0))
        return "workspace-\(baseOverflow || pendingOverflow ? Int.max : next)"
    }
}
