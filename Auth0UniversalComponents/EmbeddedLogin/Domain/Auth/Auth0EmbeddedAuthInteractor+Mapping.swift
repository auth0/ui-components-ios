import Auth0

// The SDK's answers, read for the login.
extension Auth0EmbeddedAuthInteractor {
    /// Rate limits stay inline, where the next try opens a new sign-in; anything else goes full-screen.
    nonisolated static func failure(for error: EmbeddedAuthError) -> Error {
        switch error.reason {
        case .tooManyWrongOtpAttempts, .tooManyResendAttempts, .tooManyAttempts, .tooManyLogins:
            return AuthFailure.tooManyAttempts
        default: return Auth0EmbeddedAuthError.requestFailed(message: error.displayMessage)
        }
    }

    nonisolated static func option(for action: NextAction, connection: String) -> LoginOption {
        switch action {
        case .identifyEmail, .verifyOTP(.email, _):
            return .emailOTP(connection: connection)
        case .identifyPhone, .verifyOTP(.sms, _), .verifyOTP(.voice, _):
            return .phoneOTP(connection: connection)
        case .identifyUsername:
            return .password(connection: connection)
        case .signup:
            return .signup
        case .verifyPasskey:
            return .passkey(connection: connection)
        default:
            return .unsupported(String(describing: action))
        }
    }
}
