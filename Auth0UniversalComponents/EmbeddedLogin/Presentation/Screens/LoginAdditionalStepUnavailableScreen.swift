import SwiftUI

/// More than the email code is required, but no factor this app can run is available (e.g. only SMS), or none is
/// enrolled.
public struct LoginAdditionalStepUnavailableScreen: View {
    let onSignInAgain: () -> Void
    @Environment(\.auth0Strings) private var strings

    public init(onSignInAgain: @escaping () -> Void) {
        self.onSignInAgain = onSignInAgain
    }

    public var body: some View {
        StatusLayout(
            title: strings("login.unavailable.title"),
            message: strings("login.unavailable.message")
        ) {
            LoginPrimaryButton(strings("login.unavailable.signInAgain"), action: onSignInAgain)
        }
    }
}

#Preview("Additional step unavailable") {
    LoginAdditionalStepUnavailableScreen {}
}
