import SwiftUI

/// Shown briefly before the host routes away.
public struct LoginSuccessScreen: View {
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    public init() {}

    public var body: some View {
        StatusLayout(
            title: strings("login.success.title"),
            icon: StatusIcon(systemName: "checkmark.seal.fill", color: theme.colors.foreground.success)
        )
        // Shown as the code's keyboard goes down: it must not keep the keyboard's height as a bottom inset.
        .ignoresSafeArea(.keyboard)
    }
}

#Preview("Success") { LoginSuccessScreen() }
