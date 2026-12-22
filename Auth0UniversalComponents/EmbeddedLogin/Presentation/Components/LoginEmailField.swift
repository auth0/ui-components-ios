import SwiftUI

/// The "Email" label, the field and the error under it. Holds no rules: whoever hosts it decides what's wrong.
struct LoginEmailField: View {
    @Binding var email: String
    let error: Auth0Text?
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    /// Replaces the label over the field ("Email*"). `nil` keeps "Email".
    var label: Auth0Text?
    /// What VoiceOver reads for the field ("Email, required"). `nil` keeps "Email".
    var accessibilityLabel: Auth0Text?
    /// A verified address: shown greyed and read-only, read by VoiceOver as one element ("Email, verified"), and
    /// not editable.
    var isLocked = false
    /// A request is on its way: taps and edits are ignored, but the field keeps its focus.
    var ignoresInput = false

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(label ?? LoginChannel.email.fieldLabel)
                .accessibilityHidden(accessibilityLabel != nil || isLocked)
            if isLocked { verifiedField } else { editableField }

            if let error {
                LoginInlineError(error)
                    .padding(.top, theme.spacing.xs)
            }
        }
    }

    private var editableField: some View {
        // Edits are dropped rather than the field disabled, which would take away its focus.
        let text = Binding(get: { email }, set: { if !ignoresInput { email = $0 } })
        return LoginInputField(isInvalid: error != nil) {
            TextField("", text: text, prompt: theme.fieldPrompt("name@example.com"))
                .emailInput()
                .focused(isFocused)
                .onSubmit(onSubmit)
                .allowsHitTesting(!ignoresInput)
                .accessibilityLabel(strings(accessibilityLabel ?? LoginChannel.email.fieldLabel))
                .accessibilityValue(strings(LoginFieldErrors.accessibilityValue(text: email, error: error)))
        }
    }

    private var verifiedField: some View {
        LoginInputField(isReadOnly: true) {
            Text(email)
                // One line, until large text needs the room to show the whole address.
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(strings(accessibilityLabel)
                                ?? strings(.login.a11y.verifiedField(LoginChannel.email.fieldLabel)))
        .accessibilityValue(email)
    }
}
