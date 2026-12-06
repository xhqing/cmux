import CMUXMobileCore
import CMUXAuthCore
import CmuxAuthRuntime
import Bonsplit
import CmuxCloud
import CmuxCore
import CmuxIrohTransport
import CmuxMobileRPC
import CmuxSurfaceCatalogModel
import Foundation
import Testing
#if canImport(cmux_DEV)
@testable import cmux_DEV
#elseif canImport(cmux)
@testable import cmux
#endif

@MainActor
@Suite("Native Cloud layout projection preserves panels and focus")
struct CloudNativeLayoutProjectionTests {
    @Test("Sidebar closes match UUID case and reject missing targets or mismatched receipts",
          arguments: [true, false], [true, false])
    func sidebarCloseValidatesTarget(present: Bool, validReply: Bool) async throws {
        let catalog = SurfaceCatalog()
        let machine = SurfaceMachineID.device(.init(deviceID: "close-test", tag: "test"))
        let remoteID = UUID().uuidString
        let target = UUID().uuidString
        let other = UUID().uuidString
        var closes = 0
        let coordinator = DeviceWorkspaceLayoutCoordinator(machine: machine, catalog: catalog,
            workspace: { _ in nil }, request: { method, params in
                if method == "mobile.terminal.close" {
                    closes += 1
                    #expect(params["workspace_id"] as? String == remoteID)
                    #expect(params["surface_id"] as? String == target.lowercased())
                    return try JSONSerialization.data(withJSONObject: ["closed": true,
                        "workspace_id": remoteID, "surface_id": validReply ? target : other])
                }
                #expect(method == "device.workspace.layout")
                return try JSONEncoder().encode(DeviceWorkspaceLayoutSnapshot(workspaceID: remoteID,
                    layout: .pane(id: "pane", surfaceIDs: present && closes == 0 ? [other, target] : [other],
                        selectedSurfaceID: other), revision: String(closes), sequence: UInt64(closes)))
            }, refresh: {}, isConnected: { true }, didAccept: {}, notificationCenter: NotificationCenter())
        defer { coordinator.stop() }
        do {
            try await coordinator.closeTerminal(surfaceID: target.lowercased(), remoteWorkspaceID: remoteID)
            #expect(present && validReply)
        } catch {
            #expect(!present || !validReply)
        }
        await coordinator.waitForIdle()
        #expect(closes == (present ? 1 : 0))
    }

    @Test("Closing a mirrored Mac terminal updates its owner, while teardown only detaches",
          arguments: [SurfaceProjectionEndReason.paneClosed, .workspaceTeardown, .replaced], [false, true])
    @Test("An unbound device reservation keeps its pane while its workspace keeps syncing, pending or failed",
          arguments: [false, true])
    @Test(
        "A device link routes each subscribed resize topic to its surface's mirror",
        .timeLimit(.minutes(1)),
        arguments: ["terminal.updated", "device.terminal.grid"]
    )
    private func settled(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition(), ContinuousClock.now < deadline { await Task.yield() }
        try #require(condition())
    }

    /// Materializes a device terminal the way `DeviceSurfaceProvider` does. A
    /// terminal bound to the adopted reservation takes the pane the workspace
    /// already inserted; any other terminal gets a new manual-mirror pane at
    /// the destination. `newTerminalSurface` would route to the machine
    /// instead, because the pane's selected tab is Cloud-owned. The provider
    /// falls back to a new pane when adoption fails; here every lent
    /// reservation is bound to its terminal, so that fallback would only hide
    /// a broken adoption.
    /// One device-mirrored workspace whose only projected terminal is the split source.
    @MainActor
    @Test func nativeMirrorTabInsertionHonorsTheSourceOrder() throws {
        let manager = TabManager(autoWelcomeIfNeeded: false)
        let workspace = try #require(manager.selectedWorkspace)
        let pane = try #require(workspace.bonsplitController.allPaneIds.first)
        defer { workspace.teardownAllPanels(); manager.tabs = [] }
        var ids: [String: UUID] = [:]
        for (name, index) in [("C", 0), ("A", 0), ("B", 1), ("D", 3)] {
            let panel = try #require(workspace.makeRemoteTmuxPanePanel(onInput: { _ in }, keyNameResolver: nil))
            ids[name] = try workspace.insertCloudManualMirrorPanel(panel,
                at: .tab(workspaceID: workspace.id, paneID: pane.id.uuidString, index: index),
                focus: name == "C", isLoading: false)
        }
        let expected = ["A", "B", "C", "D"].compactMap { ids[$0] }.compactMap { workspace.surfaceIdFromPanelId($0) }
        let actual = workspace.bonsplitController.tabs(inPane: pane).map(\.id)
            .filter { expected.contains($0) }
        #expect(actual == expected)
        #expect(workspace.focusedPanelId == ids["C"])
    }

    @Test func deviceLayoutCapturesNativeTabGroupsAndDividers() throws {
        let manager = TabManager(autoWelcomeIfNeeded: false)
        let workspace = try #require(manager.selectedWorkspace)
        defer { for panel in workspace.panels.values { panel.close() }; manager.tabs = [] }
        let pane = try #require(workspace.bonsplitController.allPaneIds.first)
        let first = try #require(workspace.focusedPanelId)
        var panels = [first]
        for _ in 0..<3 { panels.append(try #require(workspace.newTerminalSurface(inPane: pane, focus: false)?.id)) }
        let machine = SurfaceMachineID.cloud("layout-capture")
        let projections = panels.enumerated().map { index, panel in
            SurfaceProjection(resource: SurfaceResourceID(machine: machine, kind: .terminal, key: "t\(index)"),
                workspaceID: workspace.id, panelID: panel, remoteWorkspaceID: "remote", remoteTabID: "tab\(index)")
        }
        let placements = projections.map {
            SurfaceResourcePlacement(resource: $0.resource, remoteWorkspaceID: $0.remoteWorkspaceID, remoteTabID: $0.remoteTabID)
        }
        workspace.applyCloudWorkspaceLayout(.split(direction: .right, ratio: 0.65,
            first: .leaf(placements: Array(placements[0...1])),
            second: .split(direction: .down, ratio: 0.3,
                first: .leaf(placements: [placements[2]]), second: .leaf(placements: [placements[3]]))), projections: projections)
        workspace.bonsplitController.selectTab(try #require(workspace.surfaceIdFromPanelId(panels[1])))

        let captured = try #require(workspace.deviceWorkspaceLayoutSnapshot())
        guard case .split(let direction, let ratio, let left, let right) = captured,
              case .pane(_, let leftSurfaces, let selected) = left,
              case .split(let nestedDirection, let nestedRatio, let top, let bottom) = right,
              case .pane(_, let topSurfaces, _) = top,
              case .pane(_, let bottomSurfaces, _) = bottom else {
            Issue.record("The Mac layout tree must preserve the native nested splits"); return
        }
        #expect(direction == .horizontal && abs(ratio - 0.65) < 0.001)
        #expect(nestedDirection == .vertical && abs(nestedRatio - 0.3) < 0.001)
        #expect(leftSurfaces == Array(panels[0...1]).map(\.uuidString))
        #expect(selected == panels[1].uuidString)
        #expect(topSurfaces == [panels[2].uuidString])
        #expect(bottomSurfaces == [panels[3].uuidString])
    }

    @Test func topologyReusesPanelsAndPreservesSelectedTerminal() throws {
        let manager = TabManager()
        let workspace = try #require(manager.selectedWorkspace)
        let pane = try #require(workspace.bonsplitController.allPaneIds.first)
        let first = try #require(workspace.focusedPanelId)
        let second = try #require(workspace.newTerminalSurface(inPane: pane, focus: false)?.id)
        let third = try #require(workspace.newTerminalSurface(inPane: pane, focus: false)?.id)
        let machine = SurfaceMachineID.cloud("native-fixture")
        let projections = [first, second, third].enumerated().map { index, panel in
            SurfaceProjection(resource: SurfaceResourceID(machine: machine, kind: .terminal, key: "term_\(index)"),
                              workspaceID: workspace.id, panelID: panel, remoteWorkspaceID: "remote", remoteTabID: "tab_\(index)")
        }
        let placements = projections.map {
            SurfaceResourcePlacement(resource: $0.resource, remoteWorkspaceID: $0.remoteWorkspaceID, remoteTabID: $0.remoteTabID)
        }
        let secondTab = try #require(workspace.surfaceIdFromPanelId(second))
        workspace.bonsplitController.selectTab(secondTab)
        let originalPanels = Set(workspace.panels.keys)
        let layout = SurfaceProjectionLayout.split(direction: .right, ratio: 0.6,
            first: .leaf(placements: [placements[0]]), second: .split(direction: .down, ratio: 0.4,
                first: .leaf(placements: [placements[1]]), second: .leaf(placements: [placements[2]])))
        workspace.applyCloudWorkspaceLayout(layout, projections: projections)
        #expect(Set(workspace.panels.keys) == originalPanels)
        #expect(workspace.bonsplitController.allPaneIds.count == 3)
        #expect(workspace.bonsplitController.focusedPaneId == workspace.paneId(forPanelId: second))
        let secondPane = try #require(workspace.paneId(forPanelId: second))
        #expect(workspace.bonsplitController.selectedTab(inPane: secondPane)?.id == secondTab)
        let tree = workspace.bonsplitController.treeSnapshot()
        guard case .split(let root) = tree, case .split(let right) = root.second else {
            Issue.record("Expected the daemon split structure"); return
        }
        #expect(root.orientation == "horizontal" && right.orientation == "vertical")
        #expect(abs(root.dividerPosition - 0.6) < 0.001)
        #expect(abs(right.dividerPosition - 0.4) < 0.001)
        workspace.applyCloudWorkspaceLayout(layout, projections: projections)
        #expect(workspace.bonsplitController.treeSnapshot() == tree, "repeated refresh is a geometry no-op")
        workspace.applyCloudWorkspaceLayout(.leaf(placements: Array(placements.reversed())), projections: projections)
        #expect(workspace.bonsplitController.allPaneIds.count == 1)
        let finalPane = try #require(workspace.bonsplitController.allPaneIds.first)
        #expect(workspace.bonsplitController.tabs(inPane: finalPane).map(\.id) == [third, second, first].compactMap { workspace.surfaceIdFromPanelId($0) })
        #expect(Set(workspace.panels.keys) == originalPanels)
    }

    @Test("An incomplete Cloud layout cannot flatten an existing Bonsplit tree")
    func incompleteCloudLayoutPreservesExistingTree() throws {
        let manager = TabManager(autoWelcomeIfNeeded: false)
        let workspace = try #require(manager.selectedWorkspace)
        defer { for panel in workspace.panels.values { panel.close() }; manager.tabs = [] }
        let pane = try #require(workspace.bonsplitController.allPaneIds.first)
        let first = try #require(workspace.focusedPanelId)
        var panels = [first]
        for _ in 0..<3 {
            panels.append(try #require(workspace.newTerminalSurface(inPane: pane, focus: false)?.id))
        }
        let machine = SurfaceMachineID.cloud("incomplete-layout")
        let projections = panels.enumerated().map { index, panel in
            SurfaceProjection(
                resource: SurfaceResourceID(machine: machine, kind: .terminal, key: "term_\(index)"),
                workspaceID: workspace.id, panelID: panel,
                remoteWorkspaceID: "remote", remoteTabID: "tab_\(index)"
            )
        }
        let placements = projections.map {
            SurfaceResourcePlacement(
                resource: $0.resource,
                remoteWorkspaceID: $0.remoteWorkspaceID,
                remoteTabID: $0.remoteTabID
            )
        }
        let complete = SurfaceProjectionLayout.split(
            direction: .right, ratio: 0.65,
            first: .leaf(placements: Array(placements[0...1])),
            second: .split(
                direction: .down, ratio: 0.3,
                first: .leaf(placements: [placements[2]]),
                second: .leaf(placements: [placements[3]])
            )
        )
        workspace.applyCloudWorkspaceLayout(complete, projections: projections)
        let before = workspace.bonsplitController.treeSnapshot()

        // This models a daemon snapshot whose resource inventory has not caught
        // up with the right-most tab. Applying it would otherwise move every
        // tab to the root and silently destroy the user's nested split.
        let incomplete = SurfaceProjectionLayout.split(
            direction: .right, ratio: 0.65,
            first: .leaf(placements: Array(placements[0...1])),
            second: .leaf(placements: [placements[2]])
        )
        workspace.applyCloudWorkspaceLayout(incomplete, projections: projections)
        #expect(workspace.bonsplitController.treeSnapshot() == before)
        #expect(workspace.bonsplitController.allPaneIds.count == 3)
    }
}
