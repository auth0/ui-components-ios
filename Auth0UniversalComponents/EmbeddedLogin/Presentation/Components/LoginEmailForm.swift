import SwiftUI

/// Email entry: the field and Continue. Checks the format before handing the address on. Continue is off while that
/// check's error shows, but not after a server error, so the same address can be tried again. The text is the host's.
struct LoginEmailForm: View {
    @Binding var email: String
    let isLoading: Bool
    /// The server's error (e.g. the code couldn't be sent). Hidden once the user edits.
    let serverError: String?
    /// The bottom of the screen (an email-only screen), or right under the field (the first of several ways).
    var pinsContinueToBottom = false
    /// Another request on this screen is on its way (the passkey): the field ignores input but keeps its focus, and
    /// Continue is off, with no spinner of its own.
    var ignoresInput = false
    let onContinue: (String) -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var errors = LoginFieldErrors()
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginEmailField(email: $email, error: errors.shown(server: serverError), isFocused: $isFocused,
                            onSubmit: submit, ignoresInput: ignoresInput)
            if pinsContinueToBottom { Spacer(minLength: theme.spacing.xl) }
            LoginPrimaryButton(strings("common.continue"), isLoading: isLoading,
                               isEnabled: !email.isEmpty && errors.validation == nil && !ignoresInput, action: submit)
                .padding(.top, pinsContinueToBottom ? 0 : theme.spacing.md)
        }
        .onAppear { isFocused = true }
        .onChangeCompat(of: email) { _ in errors.userEdited() }
        .onChangeCompat(of: serverError) { if $0 != nil { errors.serverReported() } }
        .announcing(errors.shown(server: serverError))
    }

    private func submit() {
        // Return on the keyboard bypasses the button's guards.
        guard !isLoading, !ignoresInput, errors.validation == nil else { return }
        guard EmailValidator.isValid(email) else {
            errors.validation = strings("login.validation.email")
            return
        }
        onContinue(email.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
