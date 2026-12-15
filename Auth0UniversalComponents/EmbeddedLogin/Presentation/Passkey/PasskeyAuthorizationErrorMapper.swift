import AuthenticationServices

/// Reads the system sheet's error. Closing the sheet is a cancel, not an error; anything else means it couldn't run.
enum PasskeyAuthorizationErrorMapper {

    static func outcome(for error: Error) -> PasskeyOutcome {
        guard let error = error as? ASAuthorizationError, error.code == .canceled else { return .failed }
        return .cancelled
    }

    /// For the developer's console in DEBUG builds: what to check when the sheet can't run. It names the setup only,
    /// never the challenge or the passkey.
    static func debugHint(for error: Error) -> String? {
        guard let error = error as? ASAuthorizationError else { return nil }
        switch error.code {
        case .failed:
            return "The passkey sheet failed (ASAuthorizationError 1004): the app isn't associated with the passkey's "
                + "domain. Check the webcredentials:<domain> Associated Domains entitlement, the app's Team ID and "
                + "bundle ID in the Auth0 application's Device Settings, and that "
                + "https://<domain>/.well-known/apple-app-site-association lists them."
        case .canceled:
            return nil
        default:
            return "The passkey sheet failed (ASAuthorizationError \(error.code.rawValue))."
        }
    }
}
