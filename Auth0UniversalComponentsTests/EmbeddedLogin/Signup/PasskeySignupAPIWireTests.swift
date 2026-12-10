import Auth0
import AuthenticationServices
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// What Auth0.swift 4.0.0-beta.5 itself makes of a sign-up that offers a passkey, with only the network stubbed and
/// none of this SDK's code in between: the server's answers for the PRD's Scenario 20 (password required, passkey
/// optional) and Scenario 21 (both optional), the confirmation with a passkey on the wire, and the failures. The
/// sign-up flow is built on these answers, so a change in Auth0.swift shows here first.
@MainActor
@Suite(.serialized, .mockNetwork)
struct PasskeySignupAPIWireTests {

    final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [[String: Any]] = []
        /// Answers for the confirmation, one per request; the last one repeats.
        var confirmAnswers: [(status: Int, body: [String: Any])] = [(200, ["authorization_code": "code-1"])]

        var requests: [[String: Any]] { lock.withLock { _requests } }
        func record(_ body: [String: Any]) { lock.withLock { _requests.append(body) } }
        func nextConfirmAnswer() -> (status: Int, body: [String: Any]) {
            lock.withLock { confirmAnswers.count > 1 ? confirmAnswers.removeFirst() : confirmAnswers[0] }
        }
        var confirmations: [[String: Any]] {
            requests.filter { $0["action"] as? String == "action:signup:confirm:v1" }
        }
    }

    private let server = Server()

    // MARK: The server's JSON

    nonisolated(unsafe) static let rules: [String: Any] = ["min_length": 8, "character_types": ["lowercase", "number"]]

    /// A WebAuthn creation options object, as the server sends it in `authn_params_public_key`.
    nonisolated static func creationOptions(challenge: String = "c2lnbnVwLWNoYWxsZW5nZS0x") -> [String: Any] {
        ["challenge": challenge,
         "rp": ["id": "auth.example.com", "name": "Example"],
         "user": ["id": "dXNlci1oYW5kbGUtMQ", "name": "sarah.doe@example.com", "displayName": "sarah.doe@example.com"],
         "pubKeyCredParams": [["type": "public-key", "alg": -7], ["type": "public-key", "alg": -257]],
         "authenticatorSelection": ["residentKey": "required", "userVerification": "preferred"],
         "timeout": 60_000]
    }

    nonisolated static func signupOffer(password: Bool?, passkey: Bool?) -> [String: Any] {
        var methods: [String: Any] = [:]
        if let password { methods["password"] = ["required": password] }
        if let passkey { methods["passkey"] = ["required": passkey] }
        return ["action": "action:signup:v1", "identifiers": ["email": ["required": true]],
                "authentication_methods": methods]
    }

    nonisolated static func confirmEntry(password: Bool = true,
                                         passkey: [String: Any]? = creationOptions()) -> [String: Any] {
        var entry: [String: Any] = ["action": "action:signup:confirm:v1"]
        if password { entry["password_complexity_options"] = rules }
        if let passkey { entry["authn_params_public_key"] = passkey }
        return entry
    }

    nonisolated static func needs(_ next: [[String: Any]], session: String, subReason: String? = nil)
        -> (status: Int, body: [String: Any]) {
        var body: [String: Any] = ["error": "insufficient_authorization", "auth_session": session, "next": next]
        if let subReason { body["error_description"] = subReason }
        return (403, body)
    }

    /// The real Auth0.swift client over a server that offers an email sign-up with `offer` and confirms with `confirm`.
    private func auth(offer: [String: Any], confirm: [String: Any] = confirmEntry()) -> EmbeddedAuth {
        let server = self.server
        MockURLProtocol.requestHandler = { request in
            let body = request.bodyFields
            server.record(body)
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else {
                switch body["action"] as? String {
                case nil: answer = Self.needs([offer, ["action": "action:identify:email:v1"]], session: "s1")
                case "action:signup:v1": answer = Self.needs([["action": "action:identify:email:v1"]], session: "s2")
                case "action:identify:email:v1":
                    answer = Self.needs([["action": "action:challenge:email:v1", "index": 0,
                                          "identifier": "s***@example.com"]], session: "s3")
                case "action:challenge:email:v1":
                    answer = Self.needs([["action": "action:verify:otp:v1", "channel": "email"]], session: "s4")
                case "action:verify:otp:v1": answer = Self.needs([confirm], session: "s5")
                default: answer = server.nextConfirmAnswer()
                }
            }
            let data = try JSONSerialization.data(withJSONObject: answer.body)
            let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil,
                                           headerFields: ["Content-Type": "application/json"])!
            return (response, data)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return Auth0.embeddedAuth(clientId: "CLIENT", domain: "auth.example.com",
                                  session: URLSession(configuration: config))
    }

    /// The `nextActions` of a step that answers with a continuation.
    private func next(_ step: () async throws -> Void) async throws -> [NextAction] {
        do {
            try await step()
        } catch let error as EmbeddedAuthError {
            if case let .insufficientAuthorization(_, actions) = error.reason { return actions }
            throw error
        }
        Issue.record("expected a continuation")
        return []
    }

    /// authorize → signup → identify → challenge → verify: the menu with the confirmation.
    private func toTheConfirmation(_ auth: EmbeddedAuth) async throws -> (first: [NextAction], confirm: [NextAction]) {
        let first = try await next { try await auth.authorize(connection: "db").start() }
        _ = try await next { try await auth.signup().start() }
        _ = try await next { try await auth.identify("sarah.doe@example.com", type: .email).start() }
        _ = try await next { try await auth.challengeEmail(index: 0).start() }
        let confirm = try await next { _ = try await auth.verifyOtp("123456", type: .oob).start() }
        return (first, confirm)
    }

    /// `confirmSignup(passkey:)` with a fixed registration; it needs iOS 16.6 or macOS 13.5.
    private func confirmWithPasskey(_ auth: EmbeddedAuth,
                                    attestation: Data? = Data("attestation".utf8)) async throws -> Credentials {
        guard #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) else { throw CancellationError() }
        return try await auth.confirmSignup(passkey: TestSignupPasskey(attestation: attestation)).start()
    }

    private static func passkeyRequirement(in actions: [NextAction]) -> CredentialRequirement? {
        for case let .signup(_, _, passkey) in actions { return passkey }
        return nil
    }

    private static func confirmation(in actions: [NextAction]) -> (SignupPassword?, SignupPasskeyOffer?)? {
        for case let .confirmSignup(password, passkey) in actions { return (password, passkey) }
        return nil
    }

    // MARK: Scenario 20: password required, passkey optional

    @Test func scenario20_theFirstAnswerAnnouncesAnOptionalPasskey_andARequiredPassword() async throws {
        let auth = auth(offer: Self.signupOffer(password: true, passkey: false))
        let (first, confirm) = try await toTheConfirmation(auth)

        #expect(Self.passkeyRequirement(in: first) == .optional)
        let (password, passkey) = try #require(Self.confirmation(in: confirm))
        // Auth0.swift carries the first answer's requirement over to the confirmation.
        #expect(password?.isRequired == true)
        #expect(password?.complexity.minLength == 8)
        let offer = try #require(passkey)
        #expect(offer.options.relyingPartyId == "auth.example.com")
        #expect(offer.options.userName == "sarah.doe@example.com")
        #expect(offer.options.publicKeyCredentialParameters.map(\.alg) == [-7, -257])
        #expect(offer.options.residentKey == .required)
        #expect(offer.options.userVerification == .preferred)
        #expect(offer.options.timeout == 60_000)
    }

    @Test func scenario20_aPasskeyCreatesTheAccount_withoutThePasswordItReplaces() async throws {
        let auth = auth(offer: Self.signupOffer(password: true, passkey: false))
        _ = try await toTheConfirmation(auth)

        let credentials = try await confirmWithPasskey(auth)

        #expect(credentials.accessToken == "at-1")
        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] == nil)
        #expect(sent["auth_session"] as? String == "s5")
        let passkey = try #require(sent["passkey"] as? [String: Any])
        #expect(passkey["id"] as? String == "Y3JlZC0x")
        #expect(passkey["rawId"] as? String == "Y3JlZC0x")
        #expect(passkey["type"] as? String == "public-key")
        #expect(passkey["authenticatorAttachment"] as? String == "platform")
        let response = try #require(passkey["response"] as? [String: Any])
        #expect(response["clientDataJSON"] as? String == "Y2xpZW50LWRhdGE")
        #expect(response["attestationObject"] as? String == "YXR0ZXN0YXRpb24")
    }

    @Test func scenario20_thePasswordStillWorks() async throws {
        let auth = auth(offer: Self.signupOffer(password: true, passkey: false))
        _ = try await toTheConfirmation(auth)

        _ = try await auth.confirmSignup(password: "sunrise42").start()

        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] as? String == "sunrise42")
        #expect(sent["passkey"] == nil)
    }

    // MARK: Scenario 21: password optional, passkey optional

    @Test func scenario21_bothAreOptional() async throws {
        let (first, confirm) = try await toTheConfirmation(auth(offer: Self.signupOffer(password: false,
                                                                                         passkey: false)))

        #expect(Self.passkeyRequirement(in: first) == .optional)
        let (password, passkey) = try #require(Self.confirmation(in: confirm))
        #expect(password?.isRequired == false)
        #expect(passkey != nil)
    }

    @Test func scenario21_neitherIsSent_whenTheUserGoesOnWithout() async throws {
        let auth = auth(offer: Self.signupOffer(password: false, passkey: false))
        _ = try await toTheConfirmation(auth)

        _ = try await auth.confirmSignup(password: nil).start()

        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] == nil)
        #expect(sent["passkey"] == nil)
    }

    // MARK: Other offers

    @Test func noPasswordCollected_passkeyOffered_theConfirmationHasOnlyThePasskey() async throws {
        let (first, confirm) = try await toTheConfirmation(
            auth(offer: Self.signupOffer(password: nil, passkey: false), confirm: Self.confirmEntry(password: false)))

        #expect(Self.passkeyRequirement(in: first) == .optional)
        let (password, passkey) = try #require(Self.confirmation(in: confirm))
        #expect(password == nil)
        #expect(passkey != nil)
    }

    @Test func noPasskeyAnnounced_isNone() async throws {
        let (first, confirm) = try await toTheConfirmation(
            auth(offer: Self.signupOffer(password: true, passkey: nil), confirm: Self.confirmEntry(passkey: nil)))

        #expect(Self.passkeyRequirement(in: first) == CredentialRequirement.none)
        #expect(Self.confirmation(in: confirm)?.1 == nil)
    }

    @Test func aMalformedPasskeyOffer_isDropped_andThePasswordKept() async throws {
        var broken = Self.creationOptions()
        broken["pubKeyCredParams"] = [["type": "other", "alg": -7]]
        let (_, confirm) = try await toTheConfirmation(
            auth(offer: Self.signupOffer(password: true, passkey: false), confirm: Self.confirmEntry(passkey: broken)))

        let (password, passkey) = try #require(Self.confirmation(in: confirm))
        #expect(password != nil)
        #expect(passkey == nil)
    }

    @Test func anOfferWithoutES256_isStillPassedOn_soTheAppMustCheckIt() async throws {
        var rsaOnly = Self.creationOptions()
        rsaOnly["pubKeyCredParams"] = [["type": "public-key", "alg": -257]]
        let (_, confirm) = try await toTheConfirmation(
            auth(offer: Self.signupOffer(password: true, passkey: false), confirm: Self.confirmEntry(passkey: rsaOnly)))

        let offer = try #require(Self.confirmation(in: confirm)?.1)
        #expect(offer.options.publicKeyCredentialParameters.map(\.alg) == [-257])
    }

    // MARK: Failures

    @Test func aRejectedPasskey_keepsTheSession_withTheServersNewOffer() async throws {
        server.confirmAnswers = [
            Self.needs([Self.confirmEntry(passkey: Self.creationOptions(challenge: "c2lnbnVwLWNoYWxsZW5nZS0y"))],
                       session: "s6", subReason: "passkey_registration_failed"),
            (200, ["authorization_code": "code-2"])
        ]
        let auth = auth(offer: Self.signupOffer(password: true, passkey: false))
        _ = try await toTheConfirmation(auth)

        var reason: EmbeddedAuthErrorReason?
        do {
            _ = try await confirmWithPasskey(auth)
        } catch let error as EmbeddedAuthError {
            reason = error.reason
        }

        guard case let .insufficientAuthorization(.passkeyRegistrationFailed, actions)? = reason else {
            Issue.record("\(String(describing: reason))"); return
        }
        let (password, offer) = try #require(Self.confirmation(in: actions))
        #expect(password?.isRequired == true, "the requirement survives the rotated session")
        #expect(offer?.options.challengeData == Data("signup-challenge-2".utf8))
        // The next try goes out on the rotated session.
        _ = try await confirmWithPasskey(auth)
        #expect(server.confirmations.map { $0["auth_session"] as? String } == ["s5", "s6"])
    }

    @Test func aPasskeyWithoutAnAttestation_failsLocally_andKeepsTheSession() async throws {
        let auth = auth(offer: Self.signupOffer(password: true, passkey: false))
        _ = try await toTheConfirmation(auth)

        var reason: EmbeddedAuthErrorReason?
        do {
            _ = try await confirmWithPasskey(auth, attestation: nil)
        } catch let error as EmbeddedAuthError {
            reason = error.reason
        }

        guard case .invalidInput? = reason else { Issue.record("\(String(describing: reason))"); return }
        #expect(server.confirmations.isEmpty, "nothing is sent")
        _ = try await auth.confirmSignup(password: "sunrise42").start()
        #expect(server.confirmations.first?["auth_session"] as? String == "s5")
    }
}

/// A passkey registration as the system sheet returns it, with fixed bytes.
@available(iOS 16.6, macOS 13.5, visionOS 1.0, *)
struct TestSignupPasskey: SignupPasskey {
    var credentialID = Data("cred-1".utf8)
    var attachment: ASAuthorizationPublicKeyCredentialAttachment = .platform
    var rawClientDataJSON = Data("client-data".utf8)
    var rawAttestationObject: Data?

    init(attestation: Data? = Data("attestation".utf8)) {
        rawAttestationObject = attestation
    }
}
