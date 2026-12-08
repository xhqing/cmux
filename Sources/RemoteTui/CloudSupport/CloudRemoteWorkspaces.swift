import CmuxSurfaceCatalogModel
import Foundation

/// What one cmux-tui workspace on a remote machine holds, in the order the
/// sidebar opens and drags it: terminals, then browsers, then displays.
struct CloudTreeRemoteWorkspaceMembers: Equatable {
    var terminals: [SurfaceResource]
    var browsers: [SurfaceResource]
    var displays: [SurfaceResource]

    var all: [SurfaceResource] { terminals + browsers + displays }
    var ids: [SurfaceResourceID] { all.map(\.id) }
    var isEmpty: Bool { terminals.isEmpty && browsers.isEmpty && displays.isEmpty }

    static let none = CloudTreeRemoteWorkspaceMembers(terminals: [], browsers: [], displays: [])
}

/// How a `<workspace>` selector resolves on a machine.
enum CloudTreeRemoteWorkspaceLookup: Equatable {
    case found(SurfaceRemoteWorkspace, CloudTreeRemoteWorkspaceMembers)
    case ambiguous([SurfaceRemoteWorkspace])
    case notFound
}

/// Remote workspace enumeration and selector resolution for the socket's
/// `vm.workspace_*` commands, salvaged from the removed Cloud tree.
enum CloudRemoteWorkspaces {
    static func remoteWorkspaces(info: SurfaceMachineInfo?, resources: [SurfaceResource]) -> [SurfaceRemoteWorkspace] {
        var byID: [String: SurfaceRemoteWorkspace] = [:]
        for workspace in info?.remoteWorkspaces ?? [] {
            byID[workspace.id] = workspace
        }
        for resource in resources {
            for workspace in resource.remoteWorkspaces where byID[workspace.id] == nil {
                byID[workspace.id] = workspace
            }
        }
        return byID.values.sorted { lhs, rhs in
            lhs.index != rhs.index ? lhs.index < rhs.index : lhs.id < rhs.id
        }
    }

    static func remoteWorkspaces(on machine: SurfaceMachineID, snapshot: SurfaceCatalogSnapshot) -> [SurfaceRemoteWorkspace] {
        remoteWorkspaces(info: snapshot.machines.first { $0.id == machine }, resources: snapshot.resources(on: machine))
    }

    static func remoteWorkspaceMembersByWorkspace(
        resources: [SurfaceResource],
        projections: [SurfaceProjection] = []
    ) -> [String: CloudTreeRemoteWorkspaceMembers] {
        var byWorkspace: [String: CloudTreeRemoteWorkspaceMembers] = [:]
        for resource in resources {
            for workspace in resource.remoteWorkspaces {
                var members = byWorkspace[workspace.id] ?? .none
                switch resource.kind {
                case .terminal: members.terminals.append(resource)
                case .browser: members.browsers.append(resource)
                case .display: members.displays.append(resource)
                }
                byWorkspace[workspace.id] = members
            }
        }
        for member in SurfaceProjection.localWorkspaceMembers(resources: resources, projections: projections) {
            var members = byWorkspace[member.workspaceID] ?? .none
            if member.resource.kind == .browser { members.browsers.append(member.resource) }
            else { members.displays.append(member.resource) }
            byWorkspace[member.workspaceID] = members
        }
        return byWorkspace
    }

    static func remoteWorkspaceMembers(
        workspaceID: String,
        resources: [SurfaceResource],
        projections: [SurfaceProjection] = []
    ) -> CloudTreeRemoteWorkspaceMembers {
        remoteWorkspaceMembersByWorkspace(resources: resources, projections: projections)[workspaceID] ?? .none
    }

    /// Resolves `selector` — a `ws_…` id, or a workspace name when exactly one
    /// workspace on the machine carries it — against the catalog.
    static func lookupRemoteWorkspace(
        _ selector: String,
        on machine: SurfaceMachineID,
        snapshot: SurfaceCatalogSnapshot
    ) -> CloudTreeRemoteWorkspaceLookup {
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .notFound }
        let resources = snapshot.cloudWorkspaceResources(on: machine)
        let workspaces = remoteWorkspaces(
            info: snapshot.machines.first { $0.id == machine },
            resources: resources
        )
        if let byID = workspaces.first(where: { $0.id == trimmed }) {
            return .found(
                byID,
                remoteWorkspaceMembers(workspaceID: byID.id, resources: resources, projections: snapshot.projections)
            )
        }
        let byName = workspaces.filter { $0.name == trimmed }
        switch byName.count {
        case 0:
            return .notFound
        case 1:
            return .found(
                byName[0],
                remoteWorkspaceMembers(workspaceID: byName[0].id, resources: resources, projections: snapshot.projections)
            )
        default:
            return .ambiguous(byName)
        }
    }
}

/// Workspace create/delete helpers the socket's `vm.workspace_*` commands used
/// from the removed Cloud tree.
enum CloudWorkspaceActions {
    @MainActor
    static func createWorkspaceAndOpenLocally(
        machine: SurfaceMachineID,
        provider: any SurfaceProvider,
        catalog: SurfaceCatalog,
        name: String?,
        focus: Bool,
        openLocally: Bool = true,
        existingWorkspace: SurfaceRemoteWorkspace? = nil
    ) async throws -> (
        workspace: SurfaceRemoteWorkspace,
        terminal: SurfaceResource,
        opened: (workspaceID: UUID, projections: [SurfaceProjection])?
    ) {
        let host: CloudWorkspaceCreationHost?
        if openLocally {
            guard let manager = AppDelegate.shared?.preferredMainWindowContextForWorkspaceCreation(
                debugSource: "cloud.workspace.create"
            )?.tabManager else { throw CancellationError() }
            host = CloudWorkspaceCreationHost(manager: manager)
        } else {
            host = nil
        }
        return try await catalog.cloudWorkspaceCreationCoordinator.create(
            provider: provider,
            name: name,
            focus: focus,
            host: host,
            reuseFailedCreation: false,
            existingWorkspace: existingWorkspace,
            existingTerminal: nil
        )
    }

    @MainActor
    @discardableResult
    static func deleteWorkspaceAndTerminals(
        machine: SurfaceMachineID,
        provider: any SurfaceProvider,
        catalog: SurfaceCatalog,
        workspaceID: String
    ) async throws -> Int {
        let deletion = catalog.deleteCloudWorkspace(machine: machine, workspaceID: workspaceID, provider: provider)
        return try await withTaskCancellationHandler {
            try await deletion.value
        } onCancel: {
            deletion.cancel()
        }
    }
}
