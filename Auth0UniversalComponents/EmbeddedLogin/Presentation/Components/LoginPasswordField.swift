import SwiftUI

/// The "Password" label, the field and the error under it. The text is hidden until the user chooses to show it, and is
/// hidden again when the app leaves the foreground or a request starts. Holds no rules: whoever hosts it decides
/// what's wrong.
struct LoginPasswordField: View {
    /// What the password is for, so AutoFill offers the right thing.
    enum Purpose {
        /// Signing in: the password saved for the account.
        case current
        /// Creating an account: AutoFill suggests a strong password and offers to save it.
        case new
    }

    @Binding var password: String
    let error: Auth0Text?
    /// A request is on its way: the field locks.
    let isEnabled: Bool
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    /// Replaces the label over the field ("Password*"). `nil` keeps "Password".
    var label: Auth0Text?
    /// What VoiceOver reads for the field ("Password, required"). `nil` keeps "Password".
    var accessibilityLabel: Auth0Text?
    /// The grey text in the empty field. `nil` shows none.
    var prompt: String?
    var purpose: Purpose = .current
    /// A request is on its way: edits are ignored, but the field keeps its focus, which `isEnabled` would take away.
    var ignoresInput = false

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var isRevealed = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(label ?? .login.field.password)
                .accessibilityHidden(accessibilityLabel != nil)
            LoginInputField(isInvalid: error != nil) {
                entry
                    .passwordContentType(purpose)
                    .focused(isFocused)
                    .onSubmit(onSubmit)
                    .disabled(!isEnabled)
                    .allowsHitTesting(!ignoresInput)
                    .accessibilityLabel(strings(accessibilityLabel) ?? strings(.login.field.password))
            } trailing: {
                Button { isRevealed.toggle() } label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        .foregroundStyle(theme.colors.text.regular)
                        .frame(minWidth: theme.sizes.tapTarget, minHeight: theme.sizes.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled || ignoresInput)
                .accessibilityLabel(isRevealed ? strings(.login.a11y.hidePassword)
                                                : strings(.login.a11y.showPassword))
            }
            // The other kind of field is a different view: put the cursor back where the user was typing.
            .onChangeCompat(of: isRevealed) { _ in isFocused.wrappedValue = true }
            // Not left readable in the app switcher's snapshot, or on screen for the next attempt.
            .onChangeCompat(of: scenePhase) { if $0 != .active { isRevealed = false } }
            .onChangeCompat(of: isEnabled) { if !$0 { isRevealed = false } }
            .onChangeCompat(of: ignoresInput) { if $0 { isRevealed = false } }

            if let error {
                LoginInlineError(strings(error))
                    .padding(.top, theme.spacing.xs)
            }
        }
    }

    @ViewBuilder
    private var entry: some View {
        // Edits are dropped while a request runs, rather than the field disabled, which would take away its focus.
        let text = Binding(get: { password }, set: { if !ignoresInput { password = $0 } })
        if isRevealed {
            TextField("", text: text, prompt: prompt.map(theme.fieldPrompt))
        } else {
            SecureField("", text: text, prompt: prompt.map(theme.fieldPrompt))
        }
    }
}

private extension View {
    @ViewBuilder
    func passwordContentType(_ purpose: LoginPasswordField.Purpose) -> some View {
        switch purpose {
        case .current: passwordInput()
        case .new: newPasswordInput()
        }
    }
}
