import AppKit
import Foundation

/// Cloud business actions are removed with the Cloud product (Issue #166).
///
/// The entry points stay so shared chrome (surface tab bar, command palette,
/// configured actions) keeps compiling; they refuse without touching the
/// network or local state. Removing the dead UI hooks is follow-up work.
extension AppDelegate {
    @discardableResult
    func performCloudVMAction(
        tabManager: TabManager? = nil,
        preferredWindow: NSWindow? = nil,
        debugSource: String = "cloudVM"
    ) -> Bool {
        false
    }

    @discardableResult
    func performCurrentCloudVMCommand(
        _ command: CurrentCloudVMCommand,
        tabManager: TabManager? = nil,
        preferredWindow: NSWindow? = nil,
        debugSource: String = "cloudVM.current"
    ) -> Bool {
        false
    }

    @discardableResult
    func performCloudVMRestoreCommand(
        tabManager: TabManager? = nil,
        preferredWindow: NSWindow? = nil,
        debugSource: String = "cloudVM.restore"
    ) -> Bool {
        false
    }

    @discardableResult
    func performNewCloudWorkspaceOnResolvedMachineAction(
        tabManager: TabManager? = nil,
        preferredWindow: NSWindow? = nil,
        debugSource: String = "newCloudWorkspace"
    ) -> Bool {
        false
    }

    @discardableResult
    func performNewCloudMachineAction(
        tabManager: TabManager? = nil,
        preferredWindow: NSWindow? = nil,
        debugSource: String = "newCloudMachine"
    ) -> Bool {
        false
    }

    @discardableResult
    func performNewCloudWorkspaceOnCurrentMachineAction(
        tabManager: TabManager,
        vmID: String
    ) -> Bool {
        false
    }
}

extension AppDelegate {
    enum CurrentCloudVMCommand {
        case status
        case fork
        case snapshot
        case ports
        case tools
        case handoff
        case promoteTemplate

        var successTitle: String {
            switch self {
            case .status:
                return String(localized: "command.cloudVM.status.result.title", defaultValue: "Cloud VM Status")
            case .fork:
                return String(localized: "command.cloudVM.fork.result.title", defaultValue: "Cloud VM Forked")
            case .snapshot:
                return String(localized: "command.cloudVM.snapshot.result.title", defaultValue: "Cloud VM Checkpoint")
            case .ports:
                return String(localized: "command.cloudVM.ports.result.title", defaultValue: "Cloud VM Ports")
            case .tools:
                return String(localized: "command.cloudVM.tools.result.title", defaultValue: "Cloud VM Tools")
            case .handoff:
                return String(localized: "command.cloudVM.handoff.result.title", defaultValue: "Cloud VM Handoff")
            case .promoteTemplate:
                return String(localized: "command.cloudVM.template.result.title", defaultValue: "Cloud VM Template")
            }
        }

        var presentOutputOnSuccess: Bool {
            switch self {
            case .fork:
                return false
            case .status, .snapshot, .ports, .tools, .handoff, .promoteTemplate:
                return true
            }
        }

        @MainActor var commandPaletteID: String {
            switch self {
            case .fork: return ContentView.commandPaletteCloudForkCommandId
            case .snapshot: return ContentView.commandPaletteCloudSnapshotCommandId
            case .ports: return ContentView.commandPaletteCloudPortsCommandId
            case .tools: return ContentView.commandPaletteCloudToolsCommandId
            case .handoff: return ContentView.commandPaletteCloudHandoffCommandId
            case .promoteTemplate: return ContentView.commandPaletteCloudPromoteTemplateCommandId
            case .status: return ContentView.commandPaletteCloudStatusCommandId
            }
        }

        func arguments(vmId: String) -> [String] {
            switch self {
            case .status:
                return ["vm", "status", vmId]
            case .fork:
                return ["vm", "fork", vmId]
            case .snapshot:
                return ["vm", "snapshot", vmId]
            case .ports:
                return ["vm", "ports", vmId]
            case .tools:
                return ["vm", "tools", vmId]
            case .handoff:
                return ["vm", "handoff", vmId]
            case .promoteTemplate:
                return ["vm", "promote-template", vmId]
            }
        }
    }
}
