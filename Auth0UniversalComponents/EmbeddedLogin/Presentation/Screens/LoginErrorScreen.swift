import SwiftUI

/// Message with a "Try again" action. The title and the action's words can be replaced, for a flow that isn't a
/// sign-in.
public struct LoginErrorScreen: View {
    let message: String
    let title: String
    let retryTitle: String
    let onRetry: () -> Void
    @Environment(\.auth0Strings) private var strings

    public init(message: String = "", title: String = Auth0Strings.current("login.errorScreen.title"),
                retryTitle: String = Auth0Strings.current("common.tryAgain"), onRetry: @escaping () -> Void) {
        self.message = message
        self.title = title
        self.retryTitle = retryTitle
        self.onRetry = onRetry
    }

    public var body: some View {
        StatusLayout(
            title: title,
            message: message.isEmpty
                ? strings("login.errorScreen.message")
                : message,
            scrolls: true
        ) {
            LoginPrimaryButton(retryTitle, action: onRetry)
        }
    }
}

#Preview("Error") { LoginErrorScreen {} }
