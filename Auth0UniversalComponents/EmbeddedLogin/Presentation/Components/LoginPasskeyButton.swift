import SwiftUI

/// What the first screen's passkey button shows.
struct LoginPasskeyOption: Equatable {
    /// The sheet is up, or the passkey is being checked: the button spins, and the rest of the screen waits.
    var isLoading = false
    /// Why the last try didn't sign the user in. The screen shows it at the end of the buttons under "OR".
    var errorMessage: String?
}

/// "Continue with Passkey". One tap shows the system passkey sheet. Its error is the screen's to place.
struct LoginPasskeyButton: View {
    let option: LoginPasskeyOption
    let isEnabled: Bool
    let action: () -> Void

    static var title: String { Auth0Strings.current("login.passkey.continue") }

    /// The design's passkey symbol (`ic_passkey`), in the button's text colour. Also before "Create a passkey".
    static var icon: Image {
        Image("ic_passkey", bundle: ResourceBundle.default).renderingMode(.template)
    }

    var body: some View {
        LoginSecondaryButton(Self.title, icon: Self.icon, isLoading: option.isLoading, isEnabled: isEnabled,
                             action: action)
    }
}

#Preview {
    VStack(spacing: 12) {
        LoginPasskeyButton(option: LoginPasskeyOption(), isEnabled: true) {}
        LoginPasskeyButton(option: LoginPasskeyOption(isLoading: true), isEnabled: true) {}
        LoginPasskeyButton(option: LoginPasskeyOption(), isEnabled: false) {}
    }
    .padding()
}
