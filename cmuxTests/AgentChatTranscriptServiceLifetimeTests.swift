import CMUXAgentLaunch
import CmuxAgentChat
import CmuxTerminal
import CmuxTerminalCore
import Foundation
import Testing

#if canImport(cmux_DEV)
@testable import cmux_DEV
#elseif canImport(cmux)
@testable import cmux
#endif

@Suite
struct AgentChatTranscriptServiceLifetimeTests {
    private static func releaseOnCurrentThread(_ service: inout AgentChatTranscriptService?) -> Bool {
        let isBackgroundThread = !Thread.isMainThread
        service = nil
        return isBackgroundThread
    }
}

@MainActor
private final class AgentChatTranscriptServiceLifetimeProbe {
    private weak var service: AgentChatTranscriptService?
    private(set) var hadActiveUnsettledTurn = false
    private(set) var frameDemandWasActive = false
    private(set) var tickDemandWasActive = false

    var didRelease: Bool {
        service == nil
    }

    func capture(
        _ service: AgentChatTranscriptService?,
        frameDemand: RenderDemandCounter,
        tickDemand: RenderDemandCounter
    ) {
        self.service = service
        hadActiveUnsettledTurn = frameDemand.isActive && tickDemand.isActive
        frameDemandWasActive = frameDemand.isActive
        tickDemandWasActive = tickDemand.isActive
    }
}
