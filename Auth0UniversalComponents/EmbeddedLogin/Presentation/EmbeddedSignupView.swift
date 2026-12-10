import Auth0
import SwiftUI

/// Embedded sign-up against the tenant in `Auth0.plist`: the user enters their email or phone number, confirms it with
/// a one-time code, and creates the account: with a password when the connection collects one, and, when the app
/// passes `passkey: .offered`, with a passkey when the connection collects no password or the user leaves out an
/// optional one. The server decides what it asks for and in what order; a connection that
/// needs something this view can't ask for yet shows "Sign-up isn't available".
///
/// The SDK stores nothing. When the account is created, the credentials go to `onAuthenticated`, once, and keeping
/// them is the app's job. If the email or number already has an account, the server signs that user in instead, and
/// `onAuthenticated` is called the same way. To say "Account created" on the app's next screen, pass
/// `onAccountCreated`: it is called only for a new account.
public struct EmbeddedSignupView: View {
    private let connection: String?
    private let passkey: EmbeddedLoginPasskey
    private let onAccountCreated: (@MainActor () -> Void)?
    private let onAuthenticated: @MainActor (Credentials) throws -> Void
    @StateObject private var handOver: CredentialsHandOver

    /// - Parameters:
    ///   - connection: Connection to authorize against. Required; `nil` shows the error screen.
    ///   - passkey: Whether the sign-up offers "Create a passkey" when the connection offers a passkey: the account is
    ///     then created with the passkey, even when the connection requires it. It's offered when the connection
    ///     collects no password, or after "Continue without password" when the password is optional; a required
    ///     password is never replaced, and an account gets one credential, never both. The default doesn't offer it;
    ///     pass `.offered` once the app is set up for passkeys (see `EmbeddedLoginPasskey.offered`).
    ///   - onAccountCreated: Called on the main actor, once, right after `onAuthenticated` took the credentials of a
    ///     new account, so the app can say so on its next screen, for example with an "Account created" toast
    ///     (`auth0Toast(_:edge:)`). Not called when the email or number already had an account and the server signed
    ///     that user in, or when `onAuthenticated` throws. `nil`, the default, is told nothing.
    ///   - onAuthenticated: Called on the main actor, once, with the credentials as soon as the account is created.
    ///     If the closure throws, the user sees the "couldn't save" error screen and can start again; nothing is kept
    ///     by the SDK.
    public init(connection: String? = nil,
                passkey: EmbeddedLoginPasskey = .hidden,
                onAccountCreated: (@MainActor () -> Void)? = nil,
                onAuthenticated: @escaping @MainActor (Credentials) throws -> Void) {
        self.connection = connection
        self.passkey = passkey
        self.onAccountCreated = onAccountCreated
        self.onAuthenticated = onAuthenticated
        _handOver = StateObject(wrappedValue: CredentialsHandOver(onAuthenticated, deliversOnce: true))
    }

    public var body: some View {
        // Kept current on every update: the app can change its closure after the first appearance.
        handOver.handler = { [onAuthenticated] credentials in try onAuthenticated(credentials) }
        handOver.onAccountCreated = onAccountCreated
        return SignupRenderingHostView(
            interactor: Auth0SignupInteractor(credentialsDelivery: handOver, connection: connection,
                                              createsPasskeys: passkey.isAdvertised),
            passkeyAuthorizer: passkey.makeAuthorizer())
    }
}

#Preview {
    NavigationStack { EmbeddedSignupView { _ in } }
}
