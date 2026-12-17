import SwiftUI

/// Asked once a phone number is accepted, when it takes both a text and a call: how does the user want the code?
/// Continue sends it that way. Shared by sign-in and sign-up. With a password on offer too (sign-in), "OR" and a button
/// for it sit under Continue, as on the code screen. Whichever button was tapped shows the progress.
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

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selected: CodeDelivery
    /// What the last tap asked for, so only that button answers the request in flight.
    @State private var pending: Pending?

    private enum Pending { case continuing, password }

    init(sentTo: String, ways: [CodeDelivery], isLoading: Bool = false, errorMessage: String? = nil,
         onEdit: (() -> Void)? = nil, onContinue: @escaping (CodeDelivery) -> Void,
         onUsePassword: (() -> Void)? = nil, usePasswordIcon: Image? = nil) {
        self.sentTo = sentTo
        self.ways = ways
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.onEdit = onEdit
        self.onContinue = onContinue
        self.onUsePassword = onUsePassword
        self.usePasswordIcon = usePasswordIcon
        _selected = State(initialValue: ways.first ?? .text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings("login.codeDelivery.title"),
                              subtitle: strings("login.codeDelivery.subtitle", sentTo), subtitleLineLimit: nil,
                              isEditEnabled: !isLoading, onEdit: onEdit, editColor: theme.colors.foreground.linkPrimary)

            let question = strings("login.codeDelivery.question")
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

            LoginPrimaryButton(strings("common.continue"), isLoading: isLoading && pending == .continuing,
                               isEnabled: !isLoading) {
                pending = .continuing
                onContinue(selected)
            }
            .padding(.top, theme.spacing.xl)

            if let onUsePassword {
                LoginMethodDivider()
                    .padding(.vertical, theme.spacing.md)
                LoginSecondaryButton(strings("login.continueWithPassword"), icon: usePasswordIcon,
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
        case .email: return Auth0Strings.current("login.codeDelivery.email")
        case .text: return Auth0Strings.current("login.codeDelivery.text")
        case .voice: return Auth0Strings.current("login.codeDelivery.voice")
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

#Preview("Choose how – sending") {
    LoginCodeDeliveryScreen(sentTo: "+1***-***-4567", ways: [.text, .voice], isLoading: true, onEdit: {},
                            onContinue: { _ in })
}
