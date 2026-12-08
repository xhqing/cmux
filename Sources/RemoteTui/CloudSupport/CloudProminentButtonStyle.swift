import SwiftUI

extension View {
    /// `.borderedProminent` that stays blue when the window is inactive.
    func cloudProminentButtonStyle() -> some View {
        buttonStyle(.borderedProminent)
            .environment(\.controlActiveState, .key)
    }
}
