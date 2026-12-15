import Auth0
import AuthenticationServices
import Foundation

/// Async view of the authorize loop, so tests can stub it (`Request` can't be built outside Auth0).
@MainActor
protocol EmbeddedAuthClient {
    func authorize(connection: String) async throws
    func identify(_ identifier: String, type: IdentifierType) async throws
    func challengeEmail(index: Int) async throws
    func challengePhone(index: Int, deliveryMethod: PhoneDeliveryMethod) async throws
    func verifyOtp(_ code: String, type: OtpType) async throws -> Credentials
    func verifyPassword(_ password: String) async throws -> Credentials
    func challengePush(index: Int) async throws
    func verifyOob() async throws -> Credentials
    func verifyRecoveryCode(_ code: String) async throws
    func confirmRecoveryCode() async throws -> Credentials
    /// Enrolls a phone as an additional factor. Like every step that isn't the last, it always answers with a
    /// continuation: the code the server texts is read with `verifyOtp(_:type:)`. Needs `.enrollPhone` advertised.
    func enrollPhone(_ phone: String, deliveryMethod: PhoneDeliveryMethod) async throws
    /// Asks the server for a recovery code, when the tenant offers one after an enrollment. Answers with a
    /// continuation carrying the code; `confirmRecoveryCode()` finishes it. Needs `.enrollRecoveryCode` advertised.
    func enrollRecoveryCode() async throws
    /// Starts registering a new user. Like every step that isn't the last, it always answers with a continuation.
    func signup() async throws
    /// Creates the account and exchanges the code for credentials.
    /// `password` is `nil` when the connection collects none, or when the user goes on without an optional one.
    func confirmSignup(password: String?) async throws -> Credentials
    /// Signs the user in with the passkey they picked, answering the server's offer. Credentials, or a continuation
    /// when the tenant asks for more. Before iOS 16.6 and macOS 13.5 there is no passkey sign-in: it throws.
    func verifyPasskey(_ assertion: PasskeyAssertion) async throws -> Credentials
    /// Creates the account with the passkey the device just created, instead of a password, and exchanges the code for
    /// credentials. Before iOS 16.6 and macOS 13.5 there is no passkey sign-up: it throws.
    func confirmSignup(passkey: PasskeyRegistration) async throws -> Credentials
}

struct LiveEmbeddedAuthClient: EmbeddedAuthClient {
    /// The steps this flow itself has screens for: Email and SMS OTP, and a username with its password.
    static let firstFactorCapabilities: [EmbeddedCapability] = [
        .identifyEmail, .challengeEmail, .identifyPhone, .challengePhone, .verifyOTP, .identifyUsername, .verifyPassword
    ]

    /// What the login advertises so the server offers "sign up" next to its own steps. The sign-up flow runs the rest.
    static let signupCapabilities: [EmbeddedCapability] = [.signup, .confirmSignup]

    /// Whether this OS can answer a passkey offer: Auth0.swift's passkey sign-in needs iOS 16.6, macOS 13.5 or
    /// visionOS 1.
    static var supportsPasskeys: Bool {
        if #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) { return true }
        return false
    }

    /// The login's own steps, then the additional step's, each once: they can overlap (both can text a code). A
    /// passkey is advertised only when `passkey` and the OS can answer one, so the server never offers what can't be
    /// used.
    static func capabilities(adding additional: [EmbeddedCapability],
                             passkey: Bool = false) -> [EmbeddedCapability] {
        var all: [EmbeddedCapability] = []
        let passkeys: [EmbeddedCapability] = passkey && supportsPasskeys ? [.verifyPasskey] : []
        for capability in firstFactorCapabilities + passkeys + additional where !all.contains(capability) {
            all.append(capability)
        }
        return all
    }

    /// Auth0.swift's default scope.
    static let scope = "openid profile email offline_access"

    let auth: EmbeddedAuth
    /// What to advertise to `authorize`, so the server never routes to a step nothing can render.
    var capabilities: [EmbeddedCapability] = LiveEmbeddedAuthClient.firstFactorCapabilities

    func authorize(connection: String) async throws {
        try await auth.authorize(connection: connection,
                                 capabilities: capabilities,
                                 scope: Self.scope,
                                 audience: nil).start()
    }
    func identify(_ identifier: String, type: IdentifierType) async throws {
        try await auth.identify(identifier, type: type).start()
    }
    func challengeEmail(index: Int) async throws { try await auth.challengeEmail(index: index).start() }
    func challengePhone(index: Int, deliveryMethod: PhoneDeliveryMethod) async throws {
        try await auth.challengePhone(index: index, deliveryMethod: deliveryMethod).start()
    }
    func verifyOtp(_ code: String, type: OtpType) async throws -> Credentials {
        try await auth.verifyOtp(code, type: type).start()
    }
    func verifyPassword(_ password: String) async throws -> Credentials {
        try await auth.verifyPassword(password).start()
    }
    func challengePush(index: Int) async throws { try await auth.challengePush(index: index).start() }
    func verifyOob() async throws -> Credentials { try await auth.verifyOob().start() }
    func verifyRecoveryCode(_ code: String) async throws { try await auth.verifyRecoveryCode(code).start() }
    func confirmRecoveryCode() async throws -> Credentials { try await auth.confirmRecoveryCode().start() }
    func enrollPhone(_ phone: String, deliveryMethod: PhoneDeliveryMethod) async throws {
        try await auth.enrollPhone(phone, deliveryMethod: deliveryMethod).start()
    }
    func enrollRecoveryCode() async throws { try await auth.enrollRecoveryCode().start() }
    func signup() async throws { try await auth.signup().start() }
    func confirmSignup(password: String?) async throws -> Credentials {
        try await auth.confirmSignup(password: password).start()
    }
    func verifyPasskey(_ assertion: PasskeyAssertion) async throws -> Credentials {
        guard #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) else {
            throw Auth0EmbeddedAuthError.requestFailed(message: nil)
        }
        return try await auth.verifyPasskey(SubmittedPasskey(assertion)).start()
    }
    func confirmSignup(passkey: PasskeyRegistration) async throws -> Credentials {
        guard #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) else {
            throw Auth0EmbeddedAuthError.requestFailed(message: nil)
        }
        return try await auth.confirmSignup(passkey: CreatedPasskey(passkey)).start()
    }
}

/// The passkey the device created for a new account, in the shape Auth0.swift sends.
@available(iOS 16.6, macOS 13.5, visionOS 1.0, *)
private struct CreatedPasskey: SignupPasskey {
    let credentialID: Data
    let attachment: ASAuthorizationPublicKeyCredentialAttachment
    let rawClientDataJSON: Data
    let rawAttestationObject: Data?

    init(_ registration: PasskeyRegistration) {
        credentialID = registration.credentialID
        attachment = registration.attachment == .platform ? .platform : .crossPlatform
        rawClientDataJSON = registration.clientDataJSON
        rawAttestationObject = registration.attestationObject
    }
}

/// The passkey the user picked, in the shape Auth0.swift sends.
@available(iOS 16.6, macOS 13.5, visionOS 1.0, *)
private struct SubmittedPasskey: LoginPasskey {
    let userID: Data!
    let credentialID: Data
    let attachment: ASAuthorizationPublicKeyCredentialAttachment
    let rawClientDataJSON: Data
    let rawAuthenticatorData: Data!
    let signature: Data!

    init(_ assertion: PasskeyAssertion) {
        userID = assertion.userID
        credentialID = assertion.credentialID
        attachment = assertion.attachment == .platform ? .platform : .crossPlatform
        rawClientDataJSON = assertion.clientDataJSON
        rawAuthenticatorData = assertion.authenticatorData
        signature = assertion.signature
    }
}

/// Where a finished sign-in's credentials go. The SDK keeps nothing: the app that embeds the login receives them.
@MainActor
protocol CredentialsDelivering {
    /// Throws when the app can't take them; the sign-in then ends as "couldn't be saved".
    func deliver(credentials: Credentials) throws
    /// Sign-up created a new account, and its credentials have just been delivered. Not called when sign-up signed an
    /// existing user in, or for a login. Most deliveries have nothing to do here.
    func accountCreated()
}

extension CredentialsDelivering {
    func accountCreated() {}
}
