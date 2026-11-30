import SwiftUI

/// Asked once a phone number is accepted, when it takes both a text and a call: how does the user want the code?
/// Continue sends it that way. Shared by sign-in and sign-up. With a password on offer too (sign-in), "OR" and a button
/// for it sit under Continue, as on the code screen. In a sign-up whose number is optional, "Skip for now" under
/// Continue creates the account without it. Whichever button was tapped shows the progress.
struct LoginCodeDeliveryScreen: View {
    /// The number as the server masked it.
    let sentTo: String
    let ways: [CodeDelivery]
    let isLoading: Bool
    /// Why the code couldn't be sent, under the choices.
    let errorMessage: String?
    let onEdit: (() -> Void)?
    let onContinue: (CodeDelivery) -> Void
    /// `nil` hides the way to a password.
    let onUsePassword: (() -> Void)?
    let usePasswordIcon: Image?
    /// The words of the skip action under Continue, e.g. "Skip for now". `nil` hides it.
    let skipTitle: String?
    /// Called when the user skips. `nil` hides the action. It needs `skipTitle` as well.
    let onSkip: (() -> Void)?
    /// What VoiceOver adds after the skip title. `nil` adds nothing.
    let skipHint: String?

    @Environment(\.auth0Theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selected: CodeDelivery
    /// What the last tap asked for, so only that button answers the request in flight.
    @State private var pending: Pending?

    private enum Pending { case continuing, password, skipping }

    init(sentTo: String, ways: [CodeDelivery], isLoading: Bool = false, errorMessage: String? = nil,
         onEdit: (() -> Void)? = nil, onContinue: @escaping (CodeDelivery) -> Void,
         onUsePassword: (() -> Void)? = nil, usePasswordIcon: Image? = nil,
         skipTitle: String? = nil, onSkip: (() -> Void)? = nil, skipHint: String? = nil) {
        self.sentTo = sentTo
        self.ways = ways
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.onEdit = onEdit
        self.onContinue = onContinue
        self.onUsePassword = onUsePassword
        self.usePasswordIcon = usePasswordIcon
        self.skipTitle = skipTitle
        self.onSkip = onSkip
        self.skipHint = skipHint
        _selected = State(initialValue: ways.first ?? .text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: "Choose how to get your code",
                              subtitle: "We’ll send a code to \(sentTo)", subtitleLineLimit: nil,
                              isEditEnabled: !isLoading, onEdit: onEdit, editColor: theme.colors.foreground.linkPrimary)

            let question = "How do you want to receive the code?"
            LoginFieldLabel(question)
                .accessibilityHidden(true)
            // Side by side, one under the other once the text is too large for two halves.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: theme.spacing.sm))
                : AnyLayout(HStackLayout(spacing: theme.spacing.md))
            layout {
                ForEach(ways, id: \.self) { way in
                    LoginChoiceButton(way.choiceTitle, isSelected: way == selected, isEnabled: !isLoading) {
                        selected = way
                    }
                }
            }
            .padding(.horizontal, theme.spacing.xxs)
            // The buttons are one group under the question, so VoiceOver says what is being chosen.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(question)
            if let errorMessage {
                LoginInlineError(errorMessage)
                    .padding(.top, theme.spacing.xs)
            }

            LoginPrimaryButton("Continue", isLoading: isLoading && pending == .continuing, isEnabled: !isLoading) {
                pending = .continuing
                onContinue(selected)
            }
            .padding(.top, theme.spacing.xl)

            if let onSkip, let skipTitle {
                LoginSkipButton(skipTitle, hint: skipHint, isLoading: isLoading && pending == .skipping,
                                isEnabled: !isLoading) {
                    pending = .skipping
                    onSkip()
                }
                .padding(.top, theme.spacing.xs)
            }

            if let onUsePassword {
                LoginMethodDivider()
                    .padding(.vertical, theme.spacing.md)
                LoginSecondaryButton("Continue with a password", icon: usePasswordIcon,
                                     isLoading: isLoading && pending == .password, isEnabled: !isLoading) {
                    pending = .password
                    onUsePassword()
                }
            }

            Spacer()
        }
        .announcing(errorMessage)
        .embeddedScreenChrome(theme: theme, scrolls: true)
    }
}

extension CodeDelivery {
    /// The choice's name on its button.
    var choiceTitle: String {
        switch self {
        case .email: return "Email"
        case .text: return "Text message"
        case .voice: return "Voice call"
        }
    }
}

#Preview("Choose how") {
    LoginCodeDeliveryScreen(sentTo: "+1***-***-4567", ways: [.text, .voice], onContinue: { _ in })
}

#Preview("Choose how – or a password") {
    LoginCodeDeliveryScreen(sentTo: "+1***-***-4567", ways: [.text, .voice], onEdit: {}, onContinue: { _ in },
                            onUsePassword: {}, usePasswordIcon: LoginChannel.password.continueIcon)
}

#Preview("Choose how – skip for now") {
    LoginCodeDeliveryScreen(sentTo: "+1***-***-4567", ways: [.text, .voice], onEdit: {}, onContinue: { _ in },
                            skipTitle: "Skip for now", onSkip: {},
                            skipHint: "Creates your account without verifying your phone number")
}

#Preview("Choose how – sending") {
    LoginCodeDeliveryScreen(sentTo: "+1***-***-4567", ways: [.text, .voice], isLoading: true, onEdit: {},
                            onContinue: { _ in })
}
