import SwiftUI

#if DEBUG
struct AgentSessionAndNotificationDebugMenuButtons: View {
    let openReact: () -> Void
    let openSolid: () -> Void

    var body: some View {
        AgentSessionDebugMenuButtons(
            openReact: openReact,
            openSolid: openSolid
        )
        NotificationDebugMenuButtons()
    }
}
#endif
