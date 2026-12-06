import Foundation

extension TerminalController {
    /// Workspace/group list payload for the socket verbs that still return the
    /// list shape (`workspace.group.create`, group actions, workspace moves).
    ///
    /// Nested terminal summaries are no longer emitted: the list is the
    /// app-side workspace/group inventory only.
    func v2MobileWorkspaceList(
        params: [String: Any],
        tabManager resolvedTabManager: TabManager? = nil,
        createdWorkspaceID: String? = nil,
        createdTerminalID: String? = nil
    ) -> V2CallResult {
        guard let tabManager = resolvedTabManager ?? v2ResolveTabManager(params: params) else {
            return .err(code: "unavailable", message: "TabManager not available", data: nil)
        }
        let groups: [[String: Any]] = tabManager.workspaceGroups.map { group in
            [
                "group_id": group.id.uuidString,
                "name": group.name,
                "is_collapsed": group.isCollapsed,
                "is_pinned": group.isPinned,
                "anchor_workspace_id": group.anchorWorkspaceId.uuidString,
            ]
        }
        let selectedWorkspaceID = tabManager.selectedTabId
        let workspaces: [[String: Any]] = tabManager.tabs.map { workspace in
            [
                "workspace_id": workspace.id.uuidString,
                "title": workspace.title,
                "group_id": v2OrNull(workspace.groupId?.uuidString),
                "is_selected": workspace.id == selectedWorkspaceID,
            ]
        }
        return .ok([
            "workspaces": workspaces,
            "groups": groups,
            "selected_workspace_id": v2OrNull(selectedWorkspaceID?.uuidString),
            "created_workspace_id": v2OrNull(createdWorkspaceID),
            "created_terminal_id": v2OrNull(createdTerminalID),
        ])
    }
}

extension TerminalController {
    /// Rejects a present-but-malformed `workspace_id` for the socket verbs that
    /// still accept one.
    func mobileWorkspaceIDValidationError(params: [String: Any]) -> V2CallResult? {
        guard v2HasNonNullParam(params, "workspace_id"),
              v2UUID(params, "workspace_id") == nil else {
            return nil
        }
        return .err(code: "invalid_params", message: "Missing or invalid workspace_id", data: nil)
    }
}
