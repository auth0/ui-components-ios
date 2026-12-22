import Auth0
import Foundation

extension EmbeddedAuthError {
    /// The cause's own description (e.g. "The Internet connection appears to be offline."), else the
    /// server's `error_description`. The SDK's `errorDescription` is debug text and isn't shown.
    /// Reasons the SDK recognises by their `error_description` code get our own copy instead, since that
    /// code (e.g. `too_many_attempts`) isn't user-facing text. A refusal (`accessDenied`) gives the message
    /// the Action set, and `nil` when it set none: its `error_description` is a code too.
    var displayMessage: Auth0Text? {
        if let cause { return Auth0Text(cause.localizedDescription) }
        switch reason {
        case .tooManyWrongOtpAttempts, .tooManyResendAttempts, .tooManyAttempts, .tooManyLogins:
            return .login.error.tooManyAttempts
        case .tooManyAuthenticators:
            return .login.error.tooManyAuthenticators
        case .ipBlocked:
            return .login.error.ipBlocked
        case .passwordLeaked:
            return .login.error.passwordLeaked
        case .accessDenied:
            // What an Action set with api.access.deny or api.validation.error, as written (never logged). `nil`
            // when it set none: the caller then shows its own sentence.
            return customErrorMessage.map { Auth0Text($0) }
        case .consentRequired:
            return .login.error.consentRequired
        case .noActiveSession, .sessionExpired:
            return .login.error.sessionExpired
        case .noNextSteps:
            return .login.error.noNextSteps
        case .insufficientAuthorization, .noEligibleFactors, .challengeExpired, .authorizationRejected:
            return nil
        default:
            if let description = info["error_description"] as? String, !description.isEmpty {
                return Auth0Text(description)
            }
            return nil
        }
    }
}
