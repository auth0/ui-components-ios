import SwiftUI

/// The bottom sheet that asks for the code from the user's authenticator app: a close button, the title and subtitle,
/// the digit boxes and **Continue**. It is the content of a sheet the host presents over the factor list, so it draws
/// no screen of its own, and it is only used when there is a list to go back to (`TotpSurface.sheet`; otherwise the
/// full screen is drawn). The close button goes back to the list, so there is no "Verify another way" link. A code
/// being checked shows progress on Continue (the shared code form does it) and the sheet stays as it is, with no
/// centred spinner; the host locks it until the answer comes (`TotpFactor.isBusy`).
struct MfaTotpChallengeSheet: View {
    let model: TotpChallengeModel
    let messages: MfaMessages

    private var copy: TotpChallengeMessages { messages.totpChallenge }

    var body: some View {
        Auth0BottomSheet(title: Text(copy.title), subtitle: Text(copy.subtitle), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            TotpCodeEntryForm(model: model, copy: copy) { EmptyView() }
        })
    }
}

#if DEBUG
/// The sheet over a grey backdrop, the way the host presents it, locked while a code is being checked.
private struct TotpSheetPreview: View {
    let model: TotpChallengeModel
    var messages: MfaMessages = .default

    var body: some View {
        Color.gray.opacity(0.2)
            .ignoresSafeArea()
            .auth0BottomSheet(isPresented: .constant(true), isDismissLocked: model.isVerifying, size: .half) {
                MfaTotpChallengeSheet(model: model, messages: messages)
            }
    }
}

private extension MfaMessages {
    /// Long words, to see the sheet wrap and scroll.
    static var longTotpWords: MfaMessages {
        var words = MfaMessages.default
        words.totpChallenge.title = "Enter the 6-digit code from your authenticator app to keep going"
        words.totpChallenge.subtitle = "Open your authenticator app, find this account in its list, and type the six "
            + "digits it shows right now. The code changes every thirty seconds."
        words.totpChallenge.invalidCode = "That code didn't work. Wait for the next one to appear in your "
            + "authenticator app, then type it again."
        return words
    }
}

#Preview("Code") { TotpSheetPreview(model: TotpChallengeModel(canSwitch: true)) }

#Preview("Code – dark") {
    TotpSheetPreview(model: TotpChallengeModel(canSwitch: true)).preferredColorScheme(.dark)
}

#Preview("Code – checking") {
    TotpSheetPreview(model: TotpChallengeModel(isVerifying: true, canSwitch: true))
}

#Preview("Code – wrong") {
    TotpSheetPreview(model: TotpChallengeModel(isCodeRejected: true, canSwitch: true))
}

#Preview("Code – wrong, dark") {
    TotpSheetPreview(model: TotpChallengeModel(isCodeRejected: true, canSwitch: true)).preferredColorScheme(.dark)
}

#Preview("Code – no connection") {
    TotpSheetPreview(model: TotpChallengeModel(requestError: .network, canSwitch: true))
}

#Preview("Code – long words") {
    TotpSheetPreview(model: TotpChallengeModel(isCodeRejected: true, canSwitch: true),
                     messages: .longTotpWords)
}

#Preview("Code – largest text") {
    TotpSheetPreview(model: TotpChallengeModel(isCodeRejected: true, canSwitch: true))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
