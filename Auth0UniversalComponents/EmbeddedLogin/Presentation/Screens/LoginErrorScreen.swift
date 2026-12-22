import SwiftUI

/// Message with a "Try again" action. The title and the action's words can be replaced, for a flow that isn't a
/// sign-in.
public struct LoginErrorScreen: View {
    let message: Auth0Text?
    let title: Auth0Text
    let retryTitle: Auth0Text
    let onRetry: () -> Void
    @Environment(\.auth0Strings) private var strings

    public init(message: (any Auth0TextConvertible)? = nil,
                title: any Auth0TextConvertible = Auth0Text.login.errorScreen.title,
                retryTitle: any Auth0TextConvertible = Auth0Text.common.tryAgain, onRetry: @escaping () -> Void) {
        self.message = message?.auth0Text
        self.title = title.auth0Text
        self.retryTitle = retryTitle.auth0Text
        self.onRetry = onRetry
    }

    public var body: some View {
        StatusLayout(
            title: strings(title),
            // An empty message is none: the screen says something general.
            message: message.flatMap { $0.isEmpty ? nil : $0 } ?? .login.errorScreen.message,
            scrolls: true
        ) {
            LoginPrimaryButton(strings(retryTitle), action: onRetry)
        }
    }
}

#Preview("Error") { LoginErrorScreen {} }
