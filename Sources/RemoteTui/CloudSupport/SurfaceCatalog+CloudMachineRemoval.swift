import CmuxSurfaceCatalogModel
import Foundation

extension SurfaceCatalog {
    /// Called only after explicit deletion or authoritative fleet reconciliation.
    /// Unregisters the machine so its resources, projections and cloud state stop
    /// surfacing in the sidebar and commands.
    func removeCloudMachine(_ machine: SurfaceMachineID) {
        guard !machine.isLocal else { return }
        unregister(machine: machine)
    }
}
