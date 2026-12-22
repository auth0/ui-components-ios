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
    /// Every identifier is verified and the connection collects a password: the last step before the account.
    case collectPassword(SignupPasswordStep)
    /// Every identifier is verified and the connection offers a passkey, with no password or after an optional one was
    /// left out: the last step before the account.
    case createPasskey(SignupPasskeyStep)
    /// The account exists, and the tenant asks for more before it signs the user in (a second factor to set up). What
    /// runs it draws its own screens.
    case additionalStep
    case authenticated
    /// The connection offers no sign-up this flow can finish.
    case unavailable
    /// `canRetry` is false once the sign-up has ended: only "Start over" follows.
    case failed(message: Auth0Text, canRetry: Bool)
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

extension SignupStep {
    /// The screens that can show why the account was refused and send it again: the password and the passkey screens.
    /// On any other, the identifiers are already verified, and nothing the user can change there helps.
    var canRetryCredentials: Bool {
        switch self {
        case .collectPassword, .createPasskey: return true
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
}

/// An identifier the server accepted and will send a code to, once the user has chosen how.
struct SignupDeliveryStep: Equatable {
    let identifier: SignupIdentifierValue
    let challenge: SignupChallenge
}

struct SignupCodeStep: Equatable {
    let identifier: SignupIdentifierValue
    let challenge: SignupChallenge
    /// How the code on its way was sent.
    let delivery: CodeDelivery
    /// The code timed out: only a new one helps.
    var isExpired = false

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

/// The password step: what it must meet, and who the account is for.
struct SignupPasswordStep: Equatable {
    var rules: SignupPasswordRules
    /// Who the account is for, as the user entered it: the first identifier.
    let account: SignupIdentifierValue

    var isRequired: Bool { rules.isRequired }

    /// The same step, now that the server said the account needs a password.
    func requiringPassword() -> SignupPasswordStep {
        var copy = self
        copy.rules.isRequired = true
        return copy
    }
}

/// The passkey step: after the last identifier when the connection collects no password, or after "Continue without
/// password" when the password is optional.
struct SignupPasskeyStep: Equatable {
    /// The offer to answer; `nil` once there's none left, when only going on without one is.
    var passkey: SignupPasskeyChallenge?
    let account: SignupIdentifierValue
    /// The connection requires a passkey: there's no going on without one.
    let isRequired: Bool
    /// The optional password screen this one followed, which Back returns to; `nil` when there was none.
    var afterPassword: SignupPasswordStep?
}

/// What the screens send back.
enum SignupEvent: Equatable {
    case start
    /// "Start over", after the sign-up ended.
    case restart
    case submitIdentifier(SignupIdentifierValue)
    /// Continue on the form: the values it holds, without an optional field that was left empty.
    case submitForm([SignupIdentifierValue])
    case submitCode(String)
    /// A new code, the way the last one went.
    case resend
    /// Continue on the screen that asks how to get the code: send it that way.
    case chooseDelivery(CodeDelivery)
    /// Create account, with the password typed.
    case submitPassword(String)
    /// "Continue without password": the password is optional, and the account is created without one.
    case continueWithoutPassword
    /// "Create a passkey", or "Try again" after one wasn't created: the system sheet creates one, and the account is
    /// created with it.
    case createPasskey
    /// "Continue without a passkey": the account is created with neither a password nor a passkey.
    case continueWithoutPasskey
    case retry
}
