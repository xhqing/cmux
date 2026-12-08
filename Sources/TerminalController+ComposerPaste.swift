import Foundation

@MainActor
extension TerminalController {
    /// Pastes a composed multi-line block into a terminal and then submits it,
    /// for desktop surfaces that relay a message into an agent prompt (Feed
    /// "send text", notification replies).
    ///
    /// `terminal.input` is wrong for a composed block: `parsedSocketInputEvents`
    /// rewrites every `\n`/`\r` to a raw CR, so an N-line message fragments into
    /// N submissions. This sends the text as one paste, then a separate submit
    /// key turn.
    ///
    /// `submit_key` is optional: `return`/`enter` (default) or `ctrl+enter`
    /// submit; `none` pastes without submitting.
    func v2ComposerPasteBlock(params: [String: Any]) async -> V2CallResult {
        guard let text = v2RawString(params, "text"), !text.isEmpty else {
            return .err(code: "invalid_params", message: "Missing text", data: nil)
        }
        let submitKeyRaw = (v2String(params, "submit_key") ?? "return").lowercased()
        var submitKeyName: String?
        var submitKeyWasReturnIntent = false
        switch submitKeyRaw {
        case "", "return", "enter":
            submitKeyName = "return"
            submitKeyWasReturnIntent = true
        case "ctrl+enter":
            submitKeyName = "ctrl+enter"
        case "none":
            submitKeyName = nil
        default:
            return .err(code: "invalid_params", message: "Unsupported submit_key", data: ["submit_key": submitKeyRaw])
        }

        guard let resolved = mobileCanonicalTerminalTarget(params: params) else {
            return .err(code: "not_found", message: "Terminal surface not found", data: nil)
        }
        let surfaceId = resolved.surfaceID
        let terminalTarget = resolved.target
        let terminalPanel = terminalTarget.panel

        if submitKeyWasReturnIntent {
            submitKeyName = TextBoxAgentDetection.composedPromptSubmitKey(
                containsNewline: text.contains("\n") || text.contains("\r"),
                context: WorkspaceContentView.terminalAgentContext(panel: terminalPanel, workspace: resolved.workspace)
            )
        }

        let textResult = terminalTarget.sendTextResult(text)
        switch textResult {
        case .sent, .queued:
            break
        case .inputQueueFull:
            return .err(code: "input_queue_full", message: Self.terminalInputQueueFullMessage, data: nil)
        case .surfaceUnavailable:
            return .err(code: "surface_unavailable", message: Self.terminalSurfaceUnavailableMessage, data: nil)
        case .processExited:
            return .err(code: "process_exited", message: Self.terminalProcessExitedMessage, data: nil)
        }

        var submitted = false
        var submitError: String?
        if let submitKeyName {
            // Keep the paste and the submit key in separate input turns so
            // editors with a paste-protection window do not fold Enter into
            // the pasted newline.
            let generation = terminalTarget.surface.runtimeSurfaceGeneration
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return .ok([
                    "workspace_id": resolved.workspace.id.uuidString,
                    "surface_id": surfaceId.uuidString,
                    "submitted": false,
                    "submit_error": "cancelled",
                ])
            }
            guard let current = mobileCanonicalTerminalTarget(params: params)?.target,
                  current.surface === terminalTarget.surface,
                  current.surface.runtimeSurfaceGeneration == generation else {
                return .ok([
                    "workspace_id": resolved.workspace.id.uuidString,
                    "surface_id": surfaceId.uuidString,
                    "submitted": false,
                    "submit_error": "surface_changed",
                ])
            }
            let keyResult = current.sendNamedKeyResult(submitKeyName)
            if keyResult.accepted {
                submitted = true
            } else {
                switch keyResult {
                case .inputQueueFull:
                    submitError = "input_queue_full"
                case .surfaceUnavailable:
                    submitError = "surface_unavailable"
                case .processExited:
                    submitError = "process_exited"
                case .unknownKey, .sent, .queued:
                    submitError = "unknown_key"
                }
            }
        }

        terminalTarget.forceRefresh(reason: "composer.pasteBlock")

        if submitted,
           let rawEventID = v2String(params, "feed_event_id"),
           let eventID = UUID(uuidString: rawEventID) {
            _ = FeedCoordinator.shared.store?.recordTerminalReply(eventID, text: text)
        }

        var payload: [String: Any] = [
            "workspace_id": resolved.workspace.id.uuidString,
            "surface_id": terminalPanel.id.uuidString,
            "delivery": textResult == .sent ? "delivered" : "queued",
            "submitted": submitted,
        ]
        if let submitError {
            payload["submit_error"] = submitError
        }
        return .ok(payload)
    }
}
