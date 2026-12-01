import Foundation

/// What the sign-up coordinator asks the screens to show.
enum SignupStep: Equatable {
    case loading
    /// Asks for one identifier. With one identifier, the first screen, and where Edit and Back from the code screen
    /// return to. With more, only what the server asks for after the form.
    case collectIdentifier(SignupIdentifierKind)
    /// Asks for every identifier at once, when the sign-up has more than one. The first screen, and where Edit and Back
    /// from a code screen return to.
    case collectForm(SignupFormStep)
    /// The number takes more than one way to get a code: the user chooses before one is sent.
    case chooseDelivery(SignupDeliveryStep)
    /// A code went out to `identifier`.
    case collectCode(SignupCodeStep)
    case authenticated
    /// The connection offers no sign-up this flow can finish.
    case unavailable
    /// `canRetry` is false once the sign-up has ended: only "Start over" follows.
    case failed(message: String, canRetry: Bool)
}

extension SignupStep {
    /// The sign-up is over: the account exists, or only "Start over" is left. Nothing typed is needed any more.
    var endsSignup: Bool {
        switch self {
        case .authenticated, .failed(_, canRetry: false): return true
        default: return false
        }
    }
}

/// The form of a sign-up with more than one identifier: one field per kind, in the kinds' own order.
struct SignupFormStep: Equatable {
    struct Field: Equatable {
        let kind: SignupIdentifierKind
        let isRequired: Bool
        /// What the user typed for it so far; empty when nothing.
        let value: String
        /// Verified: shown, not editable, and never sent again.
        let isLocked: Bool
        /// Why the server turned this value down, shown under the field.
        let error: SignupFailure?
    }

    let fields: [Field]
    /// The optional kind the server turned down, when the account can be created without it: the form offers "Skip for
    /// now". Nil otherwise, so a form with nothing wrong has no skip.
    var skipKind: SignupIdentifierKind?
}

/// An identifier the server accepted and will send a code to, once the user has chosen how.
struct SignupDeliveryStep: Equatable {
    let identifier: SignupIdentifierValue
    let challenge: SignupChallenge
    /// The identifier is optional and the account can be created without it: the screen offers "Skip for now".
    var canSkip = false
}

struct SignupCodeStep: Equatable {
    let identifier: SignupIdentifierValue
    let challenge: SignupChallenge
    /// How the code on its way was sent.
    let delivery: CodeDelivery
    /// The code timed out: only a new one helps.
    var isExpired = false
    /// The identifier is optional and the account can be created without it: the screen offers "Skip for now".
    var canSkip = false

    init(identifier: SignupIdentifierValue, challenge: SignupChallenge, delivery: CodeDelivery) {
        self.identifier = identifier
        self.challenge = challenge
        self.delivery = delivery
    }

    func expired() -> SignupCodeStep {
        var copy = self
        copy.isExpired = true
        return copy
    }
}

/// A code was accepted and the sign-up went on to another identifier's screen, which says so ("Email verified"). Each
/// one is new, so a second one is shown even for the same kind.
struct SignupVerifiedNotice: Equatable {
    let id = UUID()
    let kind: SignupIdentifierKind
}

/// What the screens send back.
enum SignupEvent: Equatable {
    case start
    /// "Start over", after the sign-up ended.
    case restart
    case submitIdentifier(SignupIdentifierValue)
    /// Continue on the form: the values it holds, without an optional field that was left empty.
    case submitForm([SignupIdentifierValue])
    /// Skip for now on a code or delivery screen, or the way out of a failure on an optional identifier: create the
    /// account without verifying this identifier.
    case skip
    case submitCode(String)
    /// A new code, the way the last one went.
    case resend
    /// Continue on the screen that asks how to get the code: send it that way.
    case chooseDelivery(CodeDelivery)
    case retry
}
