import SwiftUI

/// Collects the username whose password is asked for next. Continue sits at the bottom of the screen.
struct LoginUsernameScreen: View {
    let title: Auth0Text
    let isLoading: Bool
    /// Server-side error (e.g. no password step for this username). Cleared from view once the user edits.
    let errorMessage: Auth0Text?
    let onContinue: (String) -> Void

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings
    @State private var username: String

    init(title: any Auth0TextConvertible = Auth0Text.login.entry.username.title,
         username: String = "",
         isLoading: Bool = false,
         errorMessage: (any Auth0TextConvertible)? = nil,
         onContinue: @escaping (String) -> Void) {
        self.title = title.auth0Text
        self._username = State(initialValue: username)
        self.isLoading = isLoading
        self.errorMessage = errorMessage?.auth0Text
        self.onContinue = onContinue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings(title))
            LoginUsernameForm(username: $username, isLoading: isLoading, serverError: errorMessage,
                              pinsContinueToBottom: true, onContinue: onContinue)
        }
        .embeddedScreenChrome(theme: theme, scrolls: true)
    }
}

#Preview("Username") {
    LoginUsernameScreen { _ in }
}

#Preview("Username – no password step") {
    LoginUsernameScreen(username: "sarah.doe",
                        errorMessage: AuthFailure.invalidPassword.message(for: .password)) { _ in }
}
