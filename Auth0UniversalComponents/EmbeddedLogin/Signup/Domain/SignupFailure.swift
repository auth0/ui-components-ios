import Auth0

/// Why a sign-up step didn't go through, and what the user can do about it. The first group stays on the screen the
/// user is on, with the message under the field. The second ends the sign-up: only "Start over" follows, because the
/// SDK clears its session on every failure except a continuation or a network error, so another try would find none.
enum SignupFailure: Error, Equatable {
    case invalidEmail
    case invalidPhone
    case invalidCode
    /// The server offered no way to send a code.
    case codeNotSent
    /// The password doesn't meet the connection's policy.
    case invalidPassword
    /// No password was sent, but the connection needs one.
    case passwordRequired
    /// A password was sent, but the connection collects none. The flow sends the confirmation again without it, so the
    /// user never sees this unless it happens twice.
    case passwordNotAccepted
    /// No passkey created the account: the sheet was closed or couldn't run, or the server didn't take the passkey.
    /// The offer still holds, so the user can try again or go on without one.
    case passkeyNotCreated
    /// No passkey created the account, and none can now: the server offers no other, or no answer came (it may have
    /// spent the challenge). Only going on without one is left.
    case passkeyUnavailable
    /// The password appears in a data breach, and the server keeps the sign-up open, so another can be sent from the
    /// same screen. Where breached password detection ends the sign-up instead, the failure is `passwordLeaked`.
    case passwordInBreach
    /// A pre-registration Action refused what the user entered, and the server keeps the sign-up open. `serverText` is
    /// the message the Action set, shown as written; nil when it set none.
    case rejectedByAction(serverText: String?)

    /// The server refused an email address or phone number in a way that closed its session (`invalid_request`), so it
    /// can't be corrected where the user is.
    case identifierRejected

    case tooManyAttempts
    case tooManyWrongCodes
    case codeExpired
    case tooManyCodesRequested
    /// The password appears in a data breach. The server ends the sign-up.
    case passwordLeaked
    /// Refused before the account existed, for example by a pre-registration Action. `serverText` is the message the
    /// Action set, shown as written; nil when it set none.
    case denied(serverText: String?)
    /// Anything else that closed the session, or an answer this flow has no screen for (a second factor after the
    /// account is created, say).
    case ended

    var isRejectedByAction: Bool {
        if case .rejectedByAction = self { return true }
        return false
    }

    /// An answer to the account request that the password screen shows, and from which another one can be sent.
    var keepsThePasswordScreen: Bool {
        self == .invalidPassword || self == .passwordInBreach || isRejectedByAction
    }

    /// About the password typed: shown under its field, which reads as invalid. Anything else on the password screen
    /// (an Action's refusal, which may be about something else) is shown above the button, with the field as it is.
    var isAboutThePassword: Bool {
        switch self {
        case .invalidPassword, .passwordRequired, .passwordInBreach: return true
        default: return false
        }
    }

    /// The password typed can't be used at all (it is in a data breach): the screen empties its field, so it isn't
    /// sent again by mistake. A password the policy refused stays, to be changed.
    var discardsTypedPassword: Bool { self == .passwordInBreach }

    var endsSignup: Bool {
        switch self {
        case .invalidEmail, .invalidPhone, .invalidCode, .codeNotSent, .invalidPassword, .passwordRequired,
             .passwordInBreach, .rejectedByAction, .passkeyNotCreated, .passkeyUnavailable:
            return false
        // Sent once more without the password first: getting it again means nothing this flow sends will do.
        case .passwordNotAccepted: return true
        case .identifierRejected, .tooManyAttempts, .tooManyWrongCodes, .codeExpired, .tooManyCodesRequested,
             .passwordLeaked, .denied, .ended:
            return true
        }
    }

    /// What the user is told, in the words of what they are verifying (an email address or a phone number).
    func message(for kind: SignupIdentifierKind) -> String {
        switch self {
        case .invalidEmail: return Auth0Strings.current("signup.failure.invalidEmail")
        case .invalidPhone: return Auth0Strings.current("signup.failure.invalidPhone")
        case .invalidCode, .codeNotSent, .codeExpired: return codeMessage(for: kind)
        case .identifierRejected:
            // One key per kind, not a noun put into a sentence: other languages give the nouns a gender.
            switch kind {
            case .email: return Auth0Strings.current("signup.failure.identifierRejected.email")
            case .phone: return Auth0Strings.current("signup.failure.identifierRejected.phone")
            }
        case .tooManyAttempts: return Auth0Strings.current("signup.failure.tooManyAttempts")
        case .tooManyWrongCodes: return Auth0Strings.current("signup.failure.tooManyWrongCodes")
        case .tooManyCodesRequested: return Auth0Strings.current("signup.failure.tooManyCodesRequested")
        case let .rejectedByAction(text):
            return text ?? Auth0Strings.current("signup.failure.rejectedByAction")
        case let .denied(text): return text ?? Auth0Strings.current("signup.failure.denied")
        case .invalidPassword, .passwordRequired, .passwordNotAccepted, .passwordInBreach, .passwordLeaked,
             .passkeyNotCreated, .passkeyUnavailable:
            return credentialMessage
        case .ended: return Auth0Strings.current("signup.failure.ended")
        }
    }
}

private extension SignupFailure {
    /// The words about the password, or the passkey that replaces it.
    var credentialMessage: String {
        switch self {
        case .passkeyNotCreated: return Auth0Strings.current("signup.failure.passkeyNotCreated")
        case .passkeyUnavailable: return Auth0Strings.current("signup.failure.passkeyUnavailable")
        case .invalidPassword: return Auth0Strings.current("signup.failure.invalidPassword")
        case .passwordInBreach: return Auth0Strings.current("signup.failure.passwordInBreach")
        case .passwordRequired: return Auth0Strings.current("signup.failure.passwordRequired")
        case .passwordLeaked: return Auth0Strings.current("signup.failure.passwordLeaked")
        default: return Auth0Strings.current("signup.failure.ended")
        }
    }

    /// The words about the code, which depend on what it was sent to.
    func codeMessage(for kind: SignupIdentifierKind) -> String {
        switch self {
        case .codeNotSent:
            switch kind {
            case .email: return Auth0Strings.current("signup.failure.codeNotSent.email")
            case .phone: return Auth0Strings.current("signup.failure.codeNotSent.phone")
            }
        case .codeExpired:
            return Self.codeExpiredMessage(recovering: kind.recoversExpiredCode)
        default:
            switch kind {
            case .email: return Auth0Strings.current("signup.failure.invalidCode.email")
            case .phone: return Auth0Strings.current("signup.failure.invalidCode.phone")
            }
        }
    }
}

extension SignupFailure {
    /// What a code that timed out says. `recovering` is a code the code screen can replace; without it, only starting
    /// again helps, whatever the identifier.
    static func codeExpiredMessage(recovering: Bool) -> String {
        recovering ? Auth0Strings.current("signup.failure.codeExpired.recovering")
            : Auth0Strings.current("signup.failure.codeExpired.final")
    }

    /// Reads the server's answer, and nil when the sign-up goes on. Since Auth0.swift 4.0.0-beta.6 the phone the server
    /// refuses, a password found in a breach, an Action's refusal and the limit of codes sent are reasons of their own.
    /// `invalid_email` still comes as a plain continuation, or in words such as "Invalid email format.", so
    /// `error_description` is what tells that one apart, and it is read here and nowhere else.
    init?(_ error: EmbeddedAuthError) {
        let description = error.info["error_description"] as? String
        // What an Action set with api.access.deny or api.validation.error, shown as written; never logged.
        let text = error.customErrorMessage
        let found = Self.fixable(error.reason, description, text) ?? Self.ending(error.reason, description, text)
        guard let failure = found else { return nil }
        self = failure
    }

    /// What the user can fix where they are: the sign-up goes on, with a message under the field.
    private static func fixable(_ reason: EmbeddedAuthErrorReason, _ description: String?, _ text: String?)
        -> SignupFailure? {
        switch (reason, description) {
        case (.insufficientAuthorization(.none, _), "invalid_email"?): return .invalidEmail
        case let (.insufficientAuthorization(.none, _), words?): return Self.rejection(in: words)
        case (.insufficientAuthorization(.invalidCode, _), _),
             (.insufficientAuthorization(.invalidIdentifierOrCode, _), _):
            return .invalidCode
        case (.insufficientAuthorization(.invalidPhone, _), _): return .invalidPhone
        case (.insufficientAuthorization(.invalidPassword, _), _): return .invalidPassword
        case (.insufficientAuthorization(.passwordLeaked, _), _): return .passwordInBreach
        case (.insufficientAuthorization(.validationError, _), _):
            return .rejectedByAction(serverText: text)
        case (.insufficientAuthorization(.passwordRequired, _), _): return .passwordRequired
        case (.insufficientAuthorization(.passwordNotAccepted, _), _): return .passwordNotAccepted
        default: return nil
        }
    }

    /// What ends the sign-up, and nil for what doesn't: the server answered and the flow goes on, or the request
    /// never arrived and the session is still there.
    private static func ending(_ reason: EmbeddedAuthErrorReason, _ description: String?, _ text: String?)
        -> SignupFailure? {
        switch (reason, description) {
        case (.invalidRequest, let words?) where Self.rejection(in: words) != nil: return .identifierRejected
        case (.tooManyAttempts, _), (.tooManyLogins, _): return .tooManyAttempts
        case (.tooManyWrongOtpAttempts, _): return .tooManyWrongCodes
        case (.challengeExpired, _): return .codeExpired
        case (.tooManyResendAttempts, _): return .tooManyCodesRequested
        case (.passwordLeaked, _): return .passwordLeaked
        case (.accessDenied, _): return .denied(serverText: text)
        // This flow sends no custom fields, so `customFieldsMaxSizeExceeded` can't be answered by sending fewer: it
        // ends with the rest of what the sign-up has no screen for.
        case (.insufficientAuthorization(.customFieldsMaxSizeExceeded, _), _): return .ended
        case (.insufficientAuthorization, _), (.network, _): return nil
        default: return .ended
        }
    }

    /// A sentence the server uses for a value it found wrong ("Invalid phone format."), as the failure it names. Only
    /// these phrases count: a sentence about a code that mentions an email ("Invalid code. Check your email.") doesn't.
    private static func rejection(in text: String) -> SignupFailure? {
        let words = text.lowercased()
        if words.contains("invalid phone") { return .invalidPhone }
        if words.contains("invalid email") { return .invalidEmail }
        return nil
    }
}
