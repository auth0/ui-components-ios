import SwiftUI

/// The recovery code the server hands over at the end of an enrollment, on a tall sheet over the list: the code and a
/// copy button, and below them, pinned together at the bottom, "I have saved this recovery code" and **Continue**
/// (enabled once that is ticked). The sheet can't be dismissed: the code is shown once, so it is never left unsaved
/// by a swipe. When the connection drops before the code arrives, the sheet says so and **Try again** asks again.
struct MfaRecoveryCodeSetupSheet: View {
    let model: RecoveryCodeChallengeModel
    let messages: MfaMessages

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    /// The user ticked that the code is saved: only then can they go on.
    @State private var hasSaved = false

    private var copy: RecoveryCodeChallengeMessages { messages.recoveryCodeChallenge }

    var body: some View {
        // `messages` looks its words up as they are shown; reading the language re-draws them when it changes.
        let _ = strings
        Auth0BottomSheet(title: Text(copy.saveTitle), subtitle: Text(copy.saveDescription), content: {
            VStack(alignment: .leading, spacing: 0) {
                if let newCode = model.newCode {
                    MfaCopyField(label: copy.fieldLabel, value: newCode, copiedTitle: copy.copied,
                                 copyLabel: copy.copyCode)
                    Text(copy.saveHelper)
                        .auth0TextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.text.regular)
                        .padding(.top, theme.spacing.sm)
                    if model.requestError == .network {
                        let network = messages.errors.network
                        MfaInlineError("\(network.title) \(network.description)")
                            .padding(.top, theme.spacing.sm)
                    }
                } else if model.requestError == .network {
                    // The connection dropped before the code came: nothing is lost, and the button asks again.
                    let network = messages.errors.network
                    MfaInlineError("\(network.title) \(network.description)")
                }
            }
            // More room between the title and the code than the sheet's default.
            .padding(.top, theme.spacing.sm)
        }, footer: {
            // The confirmation sits right above the button it unlocks, where the thumb is.
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                if model.newCode != nil {
                    MfaCheckbox(title: copy.savedConfirmation, isOn: $hasSaved)
                    MfaPrimaryButton(copy.continueButton, isLoading: model.isVerifying,
                                     isEnabled: hasSaved, action: { model.confirm() })
                } else {
                    MfaPrimaryButton(copy.tryAgain, isLoading: model.isVerifying, action: { model.retry() })
                }
            }
        })
    }
}

#Preview("Save the new one") {
    MfaRecoveryCodeSetupSheet(model: RecoveryCodeChallengeModel(newCode: "YHARATFUJJKZNV5N3X1L2ZEC"),
                              messages: .default)
}

#Preview("Save the new one – no connection") {
    MfaRecoveryCodeSetupSheet(model: RecoveryCodeChallengeModel(newCode: "YHARATFUJJKZNV5N3X1L2ZEC",
                                                                requestError: .network),
                              messages: .default)
}

#Preview("No code yet – no connection") {
    MfaRecoveryCodeSetupSheet(model: RecoveryCodeChallengeModel(requestError: .network), messages: .default)
}
