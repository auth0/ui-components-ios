import SwiftUI

/// Message with a "Try again" action. The title and the action's words can be replaced, for a flow that isn't a
/// sign-in. A second, quieter action can go under it (for example "Continue without the phone number").
public struct LoginErrorScreen: View {
    let message: String
    let title: String
    let retryTitle: String
    let onRetry: () -> Void
    let secondaryTitle: String?
    let onSecondary: (() -> Void)?
    let isSecondaryLoading: Bool

    /// Creates the error screen.
    ///
    /// - Parameters:
    ///   - message: What went wrong, under the title. Empty shows a general message.
    ///   - title: The heading.
    ///   - retryTitle: The words of the main action.
    ///   - onRetry: Called when the user takes the main action.
    ///   - secondaryTitle: The words of a second action under "Try again". `nil` hides it.
    ///   - onSecondary: Called when the user takes the second action. `nil` hides it.
    ///   - isSecondaryLoading: The second action's request is on its way: a spinner takes the place of its title, and
    ///     "Try again" is off.
    public init(message: String = "", title: String = "Sign in couldn't be completed.",
                retryTitle: String = "Try again", onRetry: @escaping () -> Void,
                secondaryTitle: String? = nil, onSecondary: (() -> Void)? = nil,
                isSecondaryLoading: Bool = false) {
        self.message = message
        self.title = title
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.secondaryTitle = secondaryTitle
        self.onSecondary = onSecondary
        self.isSecondaryLoading = isSecondaryLoading
    }

    @Environment(\.auth0Theme) private var theme

    public var body: some View {
        StatusLayout(
            title: title,
            message: message.isEmpty
                ? "We are unable to process your request. Please try again in a few minutes."
                : message,
            scrolls: true
        ) {
            VStack(spacing: theme.spacing.xs) {
                LoginPrimaryButton(retryTitle, isEnabled: !isSecondaryLoading, action: onRetry)
                if let onSecondary, let secondaryTitle {
                    LoginSkipButton(secondaryTitle, isLoading: isSecondaryLoading, isEnabled: !isSecondaryLoading,
                                    action: onSecondary)
                }
            }
        }
    }
}

#Preview("Error") { LoginErrorScreen {} }

#Preview("Error – with a second action") {
    LoginErrorScreen(message: "Check your connection and try again.", title: "Sign-up couldn't be completed.",
                     onRetry: {}, secondaryTitle: "Continue without the phone number", onSecondary: {})
}

#Preview("Error – second action loading") {
    LoginErrorScreen(message: "Check your connection and try again.", title: "Sign-up couldn't be completed.",
                     onRetry: {}, secondaryTitle: "Continue without the phone number", onSecondary: {},
                     isSecondaryLoading: true)
}
