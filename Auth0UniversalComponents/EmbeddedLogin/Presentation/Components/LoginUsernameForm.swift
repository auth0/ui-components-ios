import SwiftUI

/// Username entry: the field and Continue. A username has no format to check, so Continue is on once there is
/// something typed. The server's error hides once the user edits. The text is the host's.
struct LoginUsernameForm: View {
    @Binding var username: String
    let isLoading: Bool
    /// The server's error (e.g. no password step for this username). Hidden once the user edits.
    let serverError: Auth0Text?
    /// The bottom of the screen (a username-only screen), or right under the field (the first of several ways).
    var pinsContinueToBottom = false
    /// Another request on this screen is on its way (the passkey): the field ignores input but keeps its focus, and
    /// Continue is off, with no spinner of its own.
    var ignoresInput = false
    let onContinue: (String) -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var errors = LoginFieldErrors()
    @FocusState private var isFocused: Bool

    private var trimmed: String { username.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginUsernameField(username: $username, error: errors.shown(server: serverError), isFocused: $isFocused,
                               onSubmit: submit, ignoresInput: ignoresInput)
            if pinsContinueToBottom { Spacer(minLength: theme.spacing.xl) }
            LoginPrimaryButton(strings(.common.continue), isLoading: isLoading,
                               isEnabled: !trimmed.isEmpty && !ignoresInput,
                               action: submit)
                .padding(.top, pinsContinueToBottom ? 0 : theme.spacing.md)
        }
        .onAppear { isFocused = true }
        .onChangeCompat(of: username) { _ in errors.userEdited() }
        .onChangeCompat(of: serverError) { if $0 != nil { errors.serverReported() } }
        .announcing(errors.shown(server: serverError))
    }

    private func submit() {
        // Return on the keyboard bypasses the button's guards.
        guard !isLoading, !ignoresInput, !trimmed.isEmpty else { return }
        onContinue(trimmed)
    }
}
