import SwiftUI

/// Collects the email the code is sent to. Continue sits at the bottom of the screen.
public struct LoginEmailScreen: View {
    let title: Auth0Text
    let isLoading: Bool
    /// Server-side error (e.g. code couldn't be sent). Cleared from view once the user edits.
    let errorMessage: Auth0Text?
    let onContinue: (String) -> Void

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings
    @State private var email: String

    public init(title: any Auth0TextConvertible = Auth0Text.login.entry.email.title,
                email: String = "",
                isLoading: Bool = false,
                errorMessage: (any Auth0TextConvertible)? = nil,
                onContinue: @escaping (String) -> Void) {
        self.title = title.auth0Text
        self._email = State(initialValue: email)
        self.isLoading = isLoading
        self.errorMessage = errorMessage?.auth0Text
        self.onContinue = onContinue
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings(title))
            LoginEmailForm(email: $email, isLoading: isLoading, serverError: errorMessage, pinsContinueToBottom: true,
                           onContinue: onContinue)
        }
        .embeddedScreenChrome(theme: theme, scrolls: true)
    }
}

#Preview("Email") {
    LoginEmailScreen { _ in }
}

#Preview("Email – send failed") {
    LoginEmailScreen(email: "sarah.doe@atko.email", errorMessage: AuthFailure.codeNotSent.message(for: .email)) { _ in }
}
