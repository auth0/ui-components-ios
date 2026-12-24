import SwiftUI

/// The code boxes and **Continue** of the authenticator app step, with what they need to remember: the digits typed
/// and whether a rejection is still worth showing. The full screen and the sheet both draw it, under their own
/// heading, so the two can't drift apart. Continue shows progress while a code is being checked (the shared form does
/// it) and the boxes lock; there is no resend, because the app makes the code.
struct TotpCodeEntryForm<Actions: View>: View {
    let model: TotpChallengeModel
    let copy: TotpChallengeMessages
    /// What goes under Continue. The sheet has nothing there: its close button goes back to the list.
    @ViewBuilder let actions: () -> Actions

    @State private var code = ""
    /// Hides a rejection once the user retypes; the next rejection shows again.
    @State private var isRejectionHidden = false

    private var problem: String? {
        MfaCodeProblem(requestError: model.requestError, isCodeRejected: model.isCodeRejected,
                       isRejectionHidden: isRejectionHidden)?
            .text(noConnection: copy.noConnection, invalidCode: copy.invalidCode)
    }

    var body: some View {
        MfaCodeEntryForm(code: $code, digitCount: model.codeLength, fieldLabel: copy.fieldLabel,
                         verifyTitle: copy.verify, isVerifying: model.isVerifying, error: problem,
                         onVerify: { model.submit($0) }, actions: actions)
            .mfaTracksRejection(of: code, isRejected: model.isCodeRejected, isHidden: $isRejectionHidden)
    }
}
