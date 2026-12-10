/// What the system passkey sheet answered.
enum PasskeyOutcome: Equatable, Sendable {
    /// The user picked a passkey and the device signed the challenge with it.
    case assertion(PasskeyAssertion)
    /// The user closed the sheet, or had no passkey and dismissed it. Not an error: nothing changes.
    case cancelled
    /// The sheet couldn't run: most often the app isn't associated with the passkey's domain (`ASAuthorizationError`
    /// 1004), or the device has no way to sign.
    case failed
}

/// Shows the system passkey sheet. The sign-in and sign-up logic only see this, so they are tested without the system
/// UI.
@MainActor
protocol PasskeyAuthorizing: AnyObject {
    /// Asks the user for a passkey for `challenge`. Returns once, whatever happens: a passkey, a cancel or a failure.
    func assertion(for challenge: PasskeyChallenge) async -> PasskeyOutcome
    /// Asks the device to create a passkey for a new account. Returns once, whatever happens.
    func registration(for challenge: SignupPasskeyChallenge) async -> PasskeyRegistrationOutcome
    /// Closes the sheet, if it's up; the pending request returns `.cancelled`.
    func cancel()
}
