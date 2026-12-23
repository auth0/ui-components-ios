import SwiftUI

/// The bottom sheet that takes the code that was texted or called: the digit boxes, Verify, and a way to send another
/// (a new text, or a new call). It is the content of a sheet the host presents over the list, so it draws no screen of
/// its own. A called code has its own words (`PhoneEnrollmentMessages.CodeSheet.voice`).
struct PhoneEnrollmentCodeSheet: View {
    let model: PhoneCodeChallengeModel
    /// The words, read once: `MfaMessages` builds a factor's defaults on every read, so the body doesn't ask again.
    private let words: PhoneEnrollmentMessages

    @State private var code = ""
    /// Hides a rejection once the user retypes; the next rejection shows again.
    @State private var isRejectionHidden = false

    init(model: PhoneCodeChallengeModel, messages: MfaMessages) {
        self.model = model
        words = messages.phoneEnrollment
    }

    private var copy: PhoneEnrollmentMessages.CodeSheet { words.code }
    /// How the code went: the words that depend on it are chosen by this.
    private var way: PhoneEnrollmentWay { PhoneEnrollmentWay(model.delivery) }

    /// What went wrong, most recent first. A rejection hides once the user retypes; the others stay until the next
    /// request starts, since retyping doesn't fix them.
    private var problem: String? {
        PhoneEnrollmentCodeProblem(for: model, isRejectionHidden: isRejectionHidden)?.text(in: copy, way: way)
    }

    var body: some View {
        Auth0BottomSheet(title: Text(copy.title(model.codeLength)),
                         subtitle: Text(copy.subtitle(number: model.destination, way: way)),
                         closeLabel: Text(words.number.close),
                         onClose: { model.switchFactor() }, content: {
            MfaCodeEntryForm(code: $code, digitCount: model.codeLength, fieldLabel: copy.fieldLabel,
                             verifyTitle: copy.verify, isVerifying: model.isVerifying,
                             isLocked: model.isResending, error: problem,
                             canVerify: !model.isCodeExpired && !model.isResending, onVerify: { model.submit($0) },
                             actions: {
                // Resend stays on screen while its request runs, with the progress on it: a new code is on its way.
                if model.canResend || model.isResending {
                    MfaResendButton(remaining: model.resendAvailableIn, isBusy: model.isVerifying,
                                    isLoading: model.isResending, title: copy.resend(for: way),
                                    cooldownTitle: copy.resendCooldown(for: way), look: .text) {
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

#Preview("Code – resending") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(destination: "+15551230000", isResending: true,
                                                            canSwitch: true),
                             messages: .default)
}

#Preview("Code – called") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(delivery: .voice, destination: "+15551230000",
                                                            canResend: true, resendAvailableIn: 30, canSwitch: true),
                             messages: .default)
}

#Preview("Code – called, wrong") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(delivery: .voice, destination: "+15551230000",
                                                            isCodeRejected: true, canResend: true, canSwitch: true),
                             messages: .default)
}

#Preview("Code – wrong") {
    PhoneEnrollmentCodeSheet(model: PhoneCodeChallengeModel(destination: "+15551230000", isCodeRejected: true,
                                                            canResend: true, canSwitch: true),
                             messages: .default)
}

/// What the code sheet says is wrong, most recent first: a lost connection, then a refused new code, then a code that
/// timed out, then a wrong one. Pure, so the order is tested without drawing the sheet.
enum PhoneEnrollmentCodeProblem: Equatable {
    case noConnection
    case tooManyRequests
    case expiredCode
    case invalidCode

    /// `nil` when nothing is wrong. A rejection that the user has since retyped over (`isRejectionHidden`) is no
    /// longer shown; the others stay until the next request starts.
    init?(for model: PhoneCodeChallengeModel, isRejectionHidden: Bool) {
        switch model.requestError {
        case .network?: self = .noConnection
        case .tooManyAttempts?: self = .tooManyRequests
        default:
            if model.isCodeExpired {
                self = .expiredCode
            } else if model.isCodeRejected && !isRejectionHidden {
                self = .invalidCode
            } else {
                return nil
            }
        }
    }

    /// The words for this problem. Two of them say how the code came (a text to read, a call to listen to), so they
    /// follow `way`.
    func text(in copy: PhoneEnrollmentMessages.CodeSheet, way: PhoneEnrollmentWay = .text) -> String {
        switch self {
        case .noConnection: return copy.noConnection
        case .tooManyRequests: return copy.tooManyRequests
        case .expiredCode: return copy.expiredCode(for: way)
        case .invalidCode: return copy.invalidCode(for: way)
        }
    }
}

extension PhoneEnrollmentWay {
    /// The way a code step's delivery stands for. Said here, in the seam, with the rest that knows the phone code step.
    init(_ delivery: PhoneCodeDelivery) {
        switch delivery {
        case .text: self = .text
        case .voice: self = .voice
        }
    }
}
