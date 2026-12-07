import SwiftUI

/// What the first screen's passkey button shows.
struct LoginPasskeyOption: Equatable {
    /// The sheet is up, or the passkey is being checked: the button spins, and the rest of the screen waits.
    var isLoading = false
    /// Why the last try didn't sign the user in, under the button.
    var errorMessage: String?
}

/// "Continue with passkey", with the reason the last try failed under it. One tap shows the system passkey sheet.
struct LoginPasskeyButton: View {
    let option: LoginPasskeyOption
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.auth0Theme) private var theme

    static let title = "Continue with passkey"

    /// The passkey symbol from the SDK's assets, in the button's text colour.
    static var icon: Image {
        Image("passkey", bundle: ResourceBundle.default).renderingMode(.template)
    }

    var body: some View {
        VStack(spacing: theme.spacing.xs) {
            LoginSecondaryButton(Self.title, icon: Self.icon, isLoading: option.isLoading, isEnabled: isEnabled,
                                 action: action)
            if let errorMessage = option.errorMessage {
                LoginInlineError(errorMessage)
            }
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        LoginPasskeyButton(option: LoginPasskeyOption(), isEnabled: true) {}
        LoginPasskeyButton(option: LoginPasskeyOption(isLoading: true), isEnabled: true) {}
        LoginPasskeyButton(option: LoginPasskeyOption(errorMessage: AuthFailure.passkeyFailed.message(for: .email)),
                           isEnabled: true) {}
    }
    .padding()
}
