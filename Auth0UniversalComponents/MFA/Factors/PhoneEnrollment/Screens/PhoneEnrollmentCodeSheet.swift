import SwiftUI

/// The bottom sheet that takes the code that was texted: the digit boxes, Verify, and a way to send another. It is the
/// content of a sheet the host presents over the list, so it draws no screen of its own.
struct PhoneEnrollmentCodeSheet: View {
    let model: PhoneCodeChallengeModel
    let messages: MfaMessages

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var code = ""
    /// Hides a rejection once the user retypes; the next rejection shows again.
    @State private var isRejectionHidden = false

    private var copy: PhoneEnrollmentMessages.CodeSheet { messages.phoneEnrollment.code }

    /// What went wrong, most recent first. A rejection hides once the user retypes; the others stay until the next
    /// request starts, since retyping doesn't fix them.
    private var problem: String? {
        switch model.requestError {
        case .network?: return copy.noConnection
        case .tooManyAttempts?: return copy.tooManyRequests
        default: break
        }
        if model.isCodeExpired { return copy.expiredCode }
        return model.isCodeRejected && !isRejectionHidden ? copy.invalidCode : nil
    }

    var body: some View {
        // `messages` looks its words up as they are shown; reading the language re-draws them when it changes.
        let _ = strings
        Auth0BottomSheet(title: Text(copy.title(model.codeLength)), subtitle: Text(copy.subtitle(model.destination)),
                         closeLabel: Text(messages.phoneEnrollment.number.close),
                         onClose: { model.switchFactor() }, content: {
            MfaCodeEntryForm(code: $code, digitCount: model.codeLength, fieldLabel: copy.fieldLabel,
                             verifyTitle: copy.verify, isVerifying: model.isVerifying, error: problem,
                             canVerify: !model.isCodeExpired, onVerify: { model.submit($0) }, actions: {
                if model.canResend {
                    MfaResendButton(remaining: model.resendAvailableIn, isBusy: model.isVerifying,
                                    title: copy.resend, cooldownTitle: copy.resendCooldown, look: .text) {
                        // The old code is no use once a new one is on its way.
                        code = ""
                        model.resend()
                    }
                }
            })
        }, footer: { EmptyView() })
        .onChangeCompat(of: code) { _ in isRejectionHidden = true }
        .onChangeCompat(of: model.isCodeRejected) { if $0 { isRejectionHidden = false } }
    }
}

#Preview("Code") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(destination: "+15551230000", canResend: true,
                                                            resendAvailableIn: 30, canSwitch: true),
                             messages: .default)
}

#Preview("Code – wrong") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(destination: "+15551230000", isCodeRejected: true,
                                                            canResend: true, canSwitch: true),
                             messages: .default)
}
