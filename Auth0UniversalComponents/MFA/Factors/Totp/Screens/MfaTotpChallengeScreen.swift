import SwiftUI

/// Asks for the code from the user's authenticator app: the header, then the shared code entry form, which shows
/// progress on its button while a code is being checked. It is built from the sign-in's code screen pieces, so the two
/// look the same. There is no resend, because the app makes the code, not the server.
///
/// This is the full-screen form. With a list of factors behind it, the standard flow shows the code on a sheet
/// instead (`MfaTotpChallengeSheet`); this screen is what an app gets when it asks for the screen itself, and what
/// the flow draws when there is no list to go back to.
public struct MfaTotpChallengeScreen: View {
    let model: TotpChallengeModel
    let messages: MfaMessages

    @Environment(\.auth0Theme) private var theme

    /// Creates the screen.
    ///
    /// - Parameters:
    ///   - model: What the screen renders and the actions it calls.
    ///   - messages: The words to use.
    public init(model: TotpChallengeModel, messages: MfaMessages = .default) {
        self.model = model
        self.messages = messages
    }

    private var copy: TotpChallengeMessages { messages.totpChallenge }

    /// The screen.
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MfaCodeHeader(title: copy.title, subtitle: copy.subtitle)

            TotpCodeEntryForm(model: model, copy: copy) {
                if model.canSwitch {
                    MfaTextButton(copy.verifyAnotherWay, isEnabled: !model.isVerifying) { model.switchFactor() }
                }
            }

            Spacer()
        }
        .mfaScreenChrome(theme: theme)
    }
}

#Preview("Code") {
    MfaTotpChallengeScreen(model: TotpChallengeModel())
}

#Preview("Code – another way") {
    MfaTotpChallengeScreen(model: TotpChallengeModel(canSwitch: true))
}

#Preview("Code – verifying") {
    MfaTotpChallengeScreen(model: TotpChallengeModel(isVerifying: true))
}

#Preview("Code – rejected") {
    MfaTotpChallengeScreen(model: TotpChallengeModel(isCodeRejected: true, canSwitch: true))
}

#Preview("Code – no connection") {
    MfaTotpChallengeScreen(model: TotpChallengeModel(requestError: .network))
}
