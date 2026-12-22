import Auth0
import SwiftUI

/// The last step of a sign-up whose connection collects a password: the field, the connection's rules ticked off as the
/// user types, and **Create account**. With an optional password, **Continue without password** creates the account
/// without one.
///
/// Holds no flow. The rules only guide: Create account turns on once every one is met, and the server's answer is the
/// one that counts. Its rejection of the password shows under the field and hides once the user edits; the typed
/// password stays so it can be changed, unless it can't be used at all (it is in a data breach), when the field is
/// emptied. A refusal of the account (an Action's) shows above the button, with the field as it is. While a request
/// runs the tapped action shows the progress, the field ignores input but keeps its focus, and the other action is
/// off.
struct SignupPasswordScreen: View {
    let rules: SignupPasswordRules
    /// Who the account is for, as the user entered it, e.g. "sarah.doe@example.com".
    let account: String
    let isLoading: Bool
    /// The server's rejection of the password, under the field. Hidden once the user edits, shown again when the
    /// server reports again.
    let errorMessage: Auth0Text?
    /// Why the server refused the account, when it isn't the password (an Action's word): above the button.
    let accountErrorMessage: Auth0Text?
    /// The password typed can't be sent again: the field is emptied when this turns on.
    let discardsPassword: Bool
    let onCreateAccount: (String) -> Void
    /// Creates the account without a password. Shown only when the password is optional.
    let onContinueWithoutPassword: () -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var password = ""
    @State private var errors = LoginFieldErrors()
    /// The last tap was "Continue without password", so it, not Create account, answers the request in flight.
    @State private var isSkipping = false
    /// The field was emptied for the server, not by the user: that change doesn't hide the server's word.
    @State private var isDiscarding = false
    @FocusState private var isFocused: Bool

    init(rules: SignupPasswordRules, account: String, isLoading: Bool = false,
         errorMessage: (any Auth0TextConvertible)? = nil,
         accountErrorMessage: (any Auth0TextConvertible)? = nil, discardsPassword: Bool = false,
         onCreateAccount: @escaping (String) -> Void, onContinueWithoutPassword: @escaping () -> Void = {}) {
        self.rules = rules
        self.account = account
        self.isLoading = isLoading
        self.errorMessage = errorMessage?.auth0Text
        self.accountErrorMessage = accountErrorMessage?.auth0Text
        self.discardsPassword = discardsPassword
        self.onCreateAccount = onCreateAccount
        self.onContinueWithoutPassword = onContinueWithoutPassword
    }

    private var isSatisfied: Bool { rules.isSatisfied(by: password) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings(.signup.password.title),
                              subtitle: strings(.signup.password.subtitle(account)), subtitleLineLimit: nil)

            LoginPasswordField(password: $password, error: errors.shown(server: errorMessage), isEnabled: true,
                               isFocused: $isFocused, onSubmit: createAccount,
                               label: rules.isRequired ? .signup.password.field.required
                                   : .signup.password.field.optional,
                               accessibilityLabel: rules.isRequired ? .signup.password.field.requiredA11y
                                   : .signup.password.field.optionalA11y,
                               prompt: strings(.signup.password.field.prompt), purpose: .new, ignoresInput: isLoading)

            if !rules.rules.isEmpty {
                SignupPasswordRulesView(rules: rules, password: password)
                    .padding(.top, theme.spacing.md)
            }

            if let accountErrorMessage {
                LoginInlineError(strings(accountErrorMessage))
                    .padding(.top, theme.spacing.md)
            }

            // Off while a request runs, but not dimmed while it is the one showing progress.
            LoginPrimaryButton(strings(.signup.password.createAccount), isLoading: isLoading && !isSkipping,
                               isEnabled: isSatisfied && !isLoading, action: createAccount)
                .padding(.top, strings(accountErrorMessage) == nil ? theme.spacing.lg : theme.spacing.md)

            if !rules.isRequired {
                LoginTextActionButton(strings(.signup.password.skip),
                                      hint: strings(.signup.password.skipHintA11y),
                                      isLoading: isLoading && isSkipping, isEnabled: !isLoading) {
                    isSkipping = true
                    onContinueWithoutPassword()
                }
                .padding(.top, theme.spacing.xs)
            }
        }
        .embeddedScreenChrome(theme: theme, scrolls: true)
        .onAppear { isFocused = true }
        .onChangeCompat(of: password) { _ in
            if isDiscarding { isDiscarding = false } else { errors.userEdited() }
        }
        .onChangeCompat(of: strings(errorMessage)) { if $0 != nil { errors.serverReported() } }
        // The field's reveal is already off: it turns off while the request runs.
        .onChangeCompat(of: discardsPassword) { if $0 && !password.isEmpty { isDiscarding = true; password = "" } }
        .onChangeCompat(of: isLoading) { if !$0 { isSkipping = false } }
        // Once, when the last rule is met, instead of a word on every keystroke.
        .onChangeCompat(of: isSatisfied) {
            if $0 && !rules.rules.isEmpty { announce(strings(.signup.password.allRulesMetA11y)) }
        }
        .announcing(errors.shown(server: errorMessage))
        .announcing(strings(accountErrorMessage))
    }

    private func createAccount() {
        // Return on the keyboard bypasses the button's guards.
        guard !isLoading, isSatisfied else { return }
        isSkipping = false
        onCreateAccount(password)
    }

    private func announce(_ text: String) {
        ScreenReaderAnnouncer.announce(text)
    }
}

// MARK: - Previews

private let previewRules = SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number], isRequired: true)

#Preview("Required") {
    SignupPasswordScreen(rules: previewRules, account: "sarah.doe@example.com", onCreateAccount: { _ in })
}

#Preview("Optional") {
    SignupPasswordScreen(rules: SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number],
                                                    isRequired: false),
                         account: "sarah.doe@example.com", onCreateAccount: { _ in }, onContinueWithoutPassword: {})
}

#Preview("Every rule") {
    SignupPasswordScreen(rules: SignupPasswordRules(minLength: 12,
                                                    characterTypes: [.lowercase, .uppercase, .number, .special],
                                                    isRequired: true),
                         account: "+1 •••-•••-4567", onCreateAccount: { _ in })
}

#Preview("No rules") {
    SignupPasswordScreen(rules: SignupPasswordRules(isRequired: true), account: "sarah.doe@example.com",
                         onCreateAccount: { _ in })
}

#Preview("Rejected") {
    SignupPasswordScreen(rules: previewRules, account: "sarah.doe@example.com",
                         errorMessage: "This password isn't allowed. Choose a different one.",
                         onCreateAccount: { _ in })
}

#Preview("Refused by an Action") {
    SignupPasswordScreen(rules: previewRules, account: "sarah.doe@example.com",
                         accountErrorMessage: "Sign-ups from this domain aren't allowed.", onCreateAccount: { _ in })
}

#Preview("Creating") {
    SignupPasswordScreen(rules: previewRules, account: "sarah.doe@example.com", isLoading: true,
                         onCreateAccount: { _ in })
}
