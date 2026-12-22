import SwiftUI

/// The body of every one-time-code screen, under its header: the "One-Time Passcode" label, the digit boxes, an error
/// under them, Verify, and below it the screen's own actions (resend, "Verify another way"). Both the sign-in's code
/// screen and the SMS factor's use it, so their spacing and alignment can't drift apart.
struct CodeEntryForm<Actions: View>: View {
    @Binding var code: String
    let digitCount: Int
    let fieldLabel: Auth0Text
    let verifyTitle: Auth0Text
    /// A code is being checked: Verify shows progress and the boxes lock.
    let isVerifying: Bool
    /// Some other request is on its way (a new code, a password): the boxes lock, and Verify shows nothing.
    let isLocked: Bool
    /// Shown under the boxes, which turn red while it shows.
    let error: Auth0Text?
    /// On top of a complete code, the screen may hold Verify back (e.g. an expired code).
    let canVerify: Bool
    let onVerify: (String) -> Void
    let actions: () -> Actions

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings

    init(code: Binding<String>, digitCount: Int = 6,
         fieldLabel: any Auth0TextConvertible = Auth0Text.login.code.fieldLabel,
         verifyTitle: any Auth0TextConvertible = Auth0Text.common.verify, isVerifying: Bool, isLocked: Bool = false,
         error: (any Auth0TextConvertible)?,
         canVerify: Bool = true,
         onVerify: @escaping (String) -> Void, @ViewBuilder actions: @escaping () -> Actions) {
        self._code = code
        self.digitCount = digitCount
        self.fieldLabel = fieldLabel.auth0Text
        self.verifyTitle = verifyTitle.auth0Text
        self.isVerifying = isVerifying
        self.isLocked = isLocked
        self.error = error?.auth0Text
        self.canVerify = canVerify
        self.onVerify = onVerify
        self.actions = actions
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(strings(fieldLabel))
            LoginCodeField(code: $code, digitCount: digitCount, isError: error != nil,
                           isEnabled: !isVerifying && !isLocked)

            if let error {
                LoginInlineError(strings(error))
                    .padding(.top, theme.spacing.xs)
            }

            LoginPrimaryButton(strings(verifyTitle), isLoading: isVerifying, isEnabled: isComplete && canVerify,
                               action: verify)
                .padding(.top, theme.spacing.lg)

            actions()
                .padding(.top, theme.spacing.lg)
        }
        .announcing(strings(error))
    }

    private var isComplete: Bool { code.count == digitCount }

    private func verify() {
        guard !isVerifying, isComplete, canVerify else { return }
        onVerify(code)
    }
}
