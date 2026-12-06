import CmuxAgentChat
import CmuxTerminal
import Foundation

extension TerminalController {
    /// Advances both classic Feed attention and agent-chat state from the
    /// shared accepted-terminal-input seam.
    ///
    /// Moved out of the former `TerminalController+MobileChat.swift` when the
    /// Phone feature was removed (#160): the desktop attention routing still
    /// calls it for every explicit terminal input.
    @MainActor
    func noteAcceptedAgentInput(surfaceID: UUID, at: Date = Date()) {
        _ = agentChatTranscriptService?.noteExplicitInput(
            surfaceID: surfaceID.uuidString,
            at: at
        )
        FeedCoordinator.shared.noteExplicitInput(surfaceID: surfaceID, at: at)
    }
}
