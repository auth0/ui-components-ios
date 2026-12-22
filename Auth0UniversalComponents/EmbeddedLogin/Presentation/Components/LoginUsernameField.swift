import SwiftUI

/// The "Username" label, the field and the error under it. Holds no rules: whoever hosts it decides what's wrong.
struct LoginUsernameField: View {
    @Binding var username: String
    let error: Auth0Text?
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    /// A request is on its way: taps and edits are ignored, but the field keeps its focus.
    var ignoresInput = false

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(LoginChannel.password.fieldLabel)
            // Edits are dropped rather than the field disabled, which would take away its focus.
            LoginInputField(isInvalid: error != nil) {
                TextField("", text: Binding(get: { username }, set: { if !ignoresInput { username = $0 } }))
                    .usernameInput()
                    .focused(isFocused)
                    .onSubmit(onSubmit)
                    .allowsHitTesting(!ignoresInput)
                    .accessibilityLabel(strings(LoginChannel.password.fieldLabel))
            }

            if let error {
                LoginInlineError(error)
                    .padding(.top, theme.spacing.xs)
            }
        }
    }
}
