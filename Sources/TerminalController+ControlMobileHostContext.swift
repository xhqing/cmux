import CmuxControlSocket
import Foundation

/// The control socket's mobile-host domain after the Phone feature was removed.
///
/// The shared `CmuxControlSocket` package still declares the
/// `ControlMobileHostContext` seam (its coordinator and tests are owned by the
/// package), so the app keeps a conforming witness that reports every verb as
/// unavailable. `mobile.task.models.list` / `mobile.chat.*` keep the package
/// protocol's default implementations.
extension TerminalController: ControlMobileHostContext {
    private func mobileHostUnavailable() -> ControlCallResult {
        .err(code: "method_not_found", message: "Mobile host is unavailable", data: nil)
    }

    func controlMobileHostStatus(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileWorkspaceList(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalCreate(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalInput(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalReplay(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalViewport(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalScroll(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalMouse(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTerminalPaste(params: [String: JSONValue]) async -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileTaskAttachmentUpload(params: [String: JSONValue]) -> ControlCallResult {
        _ = params
        return mobileHostUnavailable()
    }

    func controlMobileChatSessionsDump() -> ControlCallResult {
        mobileHostUnavailable()
    }
}
