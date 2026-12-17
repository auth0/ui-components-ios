import Auth0
import SwiftUI

/// Whether the login's first screen offers to create an account.
public enum EmbeddedLoginSignup: Sendable, Equatable {
    /// The first screen links to sign-up, "Don't have an account? Sign up", when the tenant allows it. The login tells
    /// the server it can send the user to sign-up, so the server offers it next to the sign-in methods.
    case offered
    /// The login is only for signing in, and tells the server nothing about sign-up.
    case hidden
}

/// Whether the login offers to sign in with a passkey, and sign-up to create one. Off unless the app turns it on: a
/// passkey only works once the app is set up for it, which the SDK can't check.
public enum EmbeddedLoginPasskey: Sendable, Equatable {
    /// "Continue with Passkey" on the login's first screen, and "Create a passkey" at the end of a sign-up, when the
    /// tenant offers them. Pass it once the app is set up: the tenant's custom domain as the app's `Domain`, the app's
    /// Team ID and bundle ID in the Auth0 application's Device Settings, and an Associated Domains `webcredentials:`
    /// entry for the domain. Without them every passkey fails: see "Sign in with a Passkey" and "Sign up with a
    /// Passkey" in EXAMPLES.md.
    case offered
    /// No passkey button, and a passkey the server offers is never shown. The default.
    case hidden
}

extension EmbeddedLoginPasskey {
    /// Whether the login tells the server it can sign in with a passkey (it then checks the OS supports them).
    var isAdvertised: Bool { self == .offered }

    /// The system sheet the first screen uses, or `nil` for no passkey button.
    @MainActor
    func makeAuthorizer() -> PasskeyAuthorizing? {
        self == .offered ? SystemPasskeyAuthorizer() : nil
    }
}

/// Embedded Login against the tenant in `Auth0.plist`: an email or phone number with a one-time code or a password,
/// or a username with its password.
///
/// The first screen asks for whichever the tenant lists first, with a button for the other when it offers both. Once
/// it has the email or number, whichever of a code and a password the tenant lists first leads (or the one you pass as
/// `preference`), and the other is one tap away. When the tenant asks for more than the first factor, the login hands
/// over to the MFA flow in place. Report flows
/// that can't finish with `onMfaError(_:)`, and brand or replace the MFA screens through `mfa`.
///
/// The SDK stores nothing. When the user is signed in, the credentials go to `onAuthenticated`, once, and keeping
/// them is the app's job.
///
/// This view is where the two pieces are put together. The login and the MFA Core don't know each other: the login
/// only has a contract for "an additional step runs here", and `EmbeddedMfaStep` fills it.
public struct EmbeddedLoginView: View {
    private let connection: String?
    private let preference: EmbeddedLoginPreference
    private let signup: EmbeddedLoginSignup
    private let passkey: EmbeddedLoginPasskey
    private let onAccountCreated: (@MainActor () -> Void)?
    private let onAuthenticated: @MainActor (Credentials) throws -> Void
    private let mfa: MfaConfiguration
    @StateObject private var additionalStep: EmbeddedMfaStep
    /// Runs what the tenant asks for after a sign-up opened from here. The sign-in's own step above never sets anything
    /// up; this one does, when the tenant's policy asks a new user for a second step.
    @StateObject private var signupStep: EmbeddedMfaStep
    @StateObject private var handOver: CredentialsHandOver
    @Environment(\.mfaErrorHandler) private var mfaErrorHandler

    /// - Parameters:
    ///   - connection: Connection to authorize against. Required; `nil` shows the error screen.
    ///   - preference: Which way leads when the tenant offers both a code and a password for an email or number. The
    ///     default follows the order the tenant lists them in.
    ///   - signup: Whether the first screen links to sign-up when the tenant offers it. The default does; pass
    ///     `.hidden` to keep the login to signing in. How the first screen looks is set with `embeddedEntry(_:)`.
    ///   - passkey: Whether the first screen offers "Continue with Passkey", and the sign-up it opens "Create a
    ///     passkey", when the tenant does. The default doesn't; pass `.offered` once the app is set up for passkeys
    ///     (see `EmbeddedLoginPasskey.offered`).
    ///   - mfa: Copy, screens and presentation for the MFA steps. The defaults need no configuration. They also dress
    ///     the factor set-up at the end of an account created from the "Sign up" link (see `EmbeddedSignupView`); the
    ///     sign-in's own steps never set anything up.
    ///   - onAccountCreated: Called on the main actor, once, right after `onAuthenticated` took the credentials of an
    ///     account the user just created from the "Sign up" link, so the app can say so on its next screen, for
    ///     example with an "Account created" toast (`auth0Toast(_:edge:)`). Not called when the user signs in, or
    ///     when sign-up finds an existing account and signs that user in. `nil`, the default, is told nothing.
    ///   - onAuthenticated: Called on the main actor, once, with the credentials as soon as the user is signed in,
    ///     after any additional step. Store them where your app keeps its session, for example with Auth0.swift's
    ///     `CredentialsManager`. If the closure throws, the user sees the "couldn't save" error screen and can start
    ///     again; nothing is kept by the SDK. Call `clear()` on the manager first when replacing an earlier session.
    public init(connection: String? = nil, preference: EmbeddedLoginPreference = .server,
                signup: EmbeddedLoginSignup = .offered, passkey: EmbeddedLoginPasskey = .hidden,
                mfa: MfaConfiguration = MfaConfiguration(),
                onAccountCreated: (@MainActor () -> Void)? = nil,
                onAuthenticated: @escaping @MainActor (Credentials) throws -> Void) {
        self.connection = connection
        self.preference = preference
        self.signup = signup
        self.passkey = passkey
        self.onAccountCreated = onAccountCreated
        self.onAuthenticated = onAuthenticated
        self.mfa = mfa
        _additionalStep = StateObject(wrappedValue: EmbeddedMfaStep(configuration: mfa))
        _signupStep = StateObject(wrappedValue: EmbeddedMfaStep(
            configuration: mfa, bindings: EmbeddedMfaStep.enrollmentBindings))
        _handOver = StateObject(wrappedValue: CredentialsHandOver(onAuthenticated))
    }

    /// The sign-in flow. Multi-factor authentication runs in place when the tenant asks for it.
    public var body: some View {
        // Kept current on every update: the app can add, remove or replace `onMfaError`, or change its settings, after
        // the first appearance. Plain properties, so setting them doesn't redraw anything.
        additionalStep.errorHandler = mfaErrorHandler?.perform
        additionalStep.configuration = mfa
        signupStep.errorHandler = mfaErrorHandler?.perform
        signupStep.configuration = mfa
        handOver.handler = { [onAuthenticated] credentials in try onAuthenticated(credentials) }
        handOver.onAccountCreated = onAccountCreated
        return LoginRenderingHostView(
            interactor: Auth0EmbeddedAuthInteractor(credentialsDelivery: handOver, connection: connection,
                                                    preference: preference,
                                                    additionalStepCapabilities: additionalStep.capabilities,
                                                    offersSignup: signup == .offered,
                                                    offersPasskey: passkey.isAdvertised),
            additionalStep: additionalStep,
            passkeyAuthorizer: passkey.makeAuthorizer(),
            makeSignup: signup == .offered ? { backToLogin in
                AnyView(SignupRenderingHostView(
                    interactor: Auth0SignupInteractor(credentialsDelivery: handOver.forSignup(),
                                                      connection: connection, createsPasskeys: passkey.isAdvertised,
                                                      additionalStepCapabilities: signupStep.capabilities),
                    passkeyAuthorizer: passkey.makeAuthorizer(),
                    additionalStep: signupStep,
                    backToLogin: backToLogin))
            } : nil)
    }
}

#Preview {
    NavigationStack { EmbeddedLoginView { _ in } }
}
