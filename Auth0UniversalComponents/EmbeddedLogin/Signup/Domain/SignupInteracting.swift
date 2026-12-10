/// Seam over the Auth0 SDK, so the coordinator is testable. One instance per sign-up: `EmbeddedAuth` is stateful.
@MainActor
protocol SignupInteracting {
    /// Opens a sign-up: `authorize`, then `signup()`. Throws `SignupUnavailable` when the connection offers none this
    /// flow can finish.
    func open() async throws -> SignupMenu
    /// Which identifiers the sign-up asks for, and which are required. Read from the first answer by `open()`, so it
    /// is empty until then.
    var roles: SignupRoles { get }
    func identify(_ identifier: SignupIdentifierValue) async throws -> SignupMenu
    /// Sends a code the way given. A code sent again is the same call.
    func sendCode(_ challenge: SignupChallenge, via delivery: CodeDelivery) async throws
    func verify(code: String) async throws -> SignupProgress
    /// Creates the account, with `password` when the connection collects one (`nil` when it collects none, or the user
    /// goes on without an optional one). The credentials are already with the app when it returns, and the app has
    /// been told an account was created.
    func confirm(password: String?) async throws
    /// Creates the account with the passkey the device created, instead of a password. Returns `nil` once it exists
    /// (the credentials are with the app, which has been told an account was created), or the server's new menu when
    /// it didn't accept the passkey: a new offer, or none. Throws `SignupFailure.passkeyNotCreated` when nothing was
    /// sent, and `.passkeyUnavailable` when no answer came.
    func confirm(passkey: PasskeyRegistration) async throws -> SignupMenu?
}

/// The connection offers no sign-up this flow can finish.
struct SignupUnavailable: Error, Equatable {}
