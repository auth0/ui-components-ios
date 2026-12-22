import SwiftUI

/// The passkey step of a sign-up: **Create a passkey**, who it's for, the reasons to create one, and **Continue without
/// a passkey**, which creates the account with no passkey. It follows the last verified identifier when the connection
/// collects no password, or "Continue without password" when the password is optional.
///
/// Holds no flow. When a passkey wasn't created (the sheet was closed or couldn't run, or the server didn't take it),
/// the reason shows above the button, which then reads **Try again**; when there's no passkey left to create, only
/// going on without one stays. While a request runs the tapped action shows the progress and the other is off.
struct SignupPasskeyScreen: View {
    /// Who the account is for, as the user entered it, e.g. "sarah.doe@example.com".
    let account: String
    /// Whether there's a passkey to create: after one the server didn't take, it may offer no other.
    let offersPasskey: Bool
    /// Whether the account can be created without a passkey.
    let canSkip: Bool
    let isLoading: Bool
    /// Why the last passkey didn't create the account; shown above the button.
    let errorMessage: Auth0Text?
    var benefits: [SignupPasskeyBenefit] = SignupPasskeyBenefit.standard
    let onCreatePasskey: () -> Void
    let onContinueWithoutPasskey: () -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    /// The last tap was "Continue without a passkey", so it, not the passkey, answers the request in flight.
    @State private var isSkipping = false
    /// A passkey wasn't created: the button reads **Try again** from then on, also while the next try runs (the
    /// request clears the error as it starts).
    @State private var hasFailed = false

    init(account: String, offersPasskey: Bool = true, canSkip: Bool = true, isLoading: Bool = false,
         errorMessage: (any Auth0TextConvertible)? = nil,
         benefits: [SignupPasskeyBenefit] = SignupPasskeyBenefit.standard,
         onCreatePasskey: @escaping () -> Void, onContinueWithoutPasskey: @escaping () -> Void = {}) {
        self.account = account
        self.offersPasskey = offersPasskey
        self.canSkip = canSkip
        self.isLoading = isLoading
        self.errorMessage = errorMessage?.auth0Text
        self.benefits = benefits
        self.onCreatePasskey = onCreatePasskey
        self.onContinueWithoutPasskey = onContinueWithoutPasskey
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings(.signup.passkey.title),
                              subtitle: strings(.signup.passkey.subtitle(account)), subtitleLineLimit: nil)

            // The header leaves the same space under itself as on every other screen of the flow.
            SignupPasskeyBenefits(benefits: benefits)

            VStack(alignment: .leading, spacing: theme.spacing.md) {
                if let errorMessage {
                    LoginInlineError(strings(errorMessage))
                }
                if offersPasskey {
                    // The passkey symbol before the title, as FIDO recommends for an action that creates one.
                    LoginPrimaryButton(hasFailed ? strings(.signup.passkey.tryAgain) : strings(.signup.passkey.create),
                                       icon: LoginPasskeyButton.icon,
                                       isLoading: isLoading && !isSkipping, isEnabled: !isLoading) {
                        isSkipping = false
                        onCreatePasskey()
                    }
                    .accessibilityHint(strings(.signup.passkey.createHintA11y))
                }
                if canSkip {
                    LoginTextActionButton(strings(.signup.passkey.skip), hint: strings(.signup.passkey.skipHintA11y),
                                          isLoading: isLoading && isSkipping, isEnabled: !isLoading) {
                        isSkipping = true
                        onContinueWithoutPasskey()
                    }
                }
            }
            // The same room between the reasons and the button as on My Account's passkey enrollment screen.
            .padding(.top, theme.spacing.xxxl)
        }
        .embeddedScreenChrome(theme: theme, scrolls: true)
        .onAppear { if errorMessage != nil { hasFailed = true } }
        .onChangeCompat(of: strings(errorMessage)) { if $0 != nil { hasFailed = true } }
        .onChangeCompat(of: isLoading) { if !$0 { isSkipping = false } }
        .announcing(strings(errorMessage))
    }
}

// MARK: - Previews

#Preview("Offer") {
    SignupPasskeyScreen(account: "sarah.doe@example.com", onCreatePasskey: {})
}

#Preview("Not created") {
    SignupPasskeyScreen(account: "sarah.doe@example.com",
                        errorMessage: SignupFailure.passkeyNotCreated.message(for: .email), onCreatePasskey: {})
}

#Preview("No passkey left") {
    SignupPasskeyScreen(account: "sarah.doe@example.com", offersPasskey: false,
                        errorMessage: SignupFailure.passkeyUnavailable.message(for: .email), onCreatePasskey: {})
}

#Preview("Creating") {
    SignupPasskeyScreen(account: "sarah.doe@example.com", isLoading: true, onCreatePasskey: {})
}
