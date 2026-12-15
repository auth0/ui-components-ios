import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// What Auth0.swift 4.0.0-beta.6 itself makes of an enrollment, with only the network stubbed and none of this SDK's
/// code in between: the menu the server offers, the phone sent, the code read back, the recovery code that can follow,
/// and the failures. The enrollment factors are built on these answers, so a change in Auth0.swift shows here first.
@MainActor
@Suite(.serialized, .mockNetwork)
struct EmbeddedEnrollWireTests {

    final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [[String: Any]] = []
        /// Whether a right code is followed by a recovery code before the credentials.
        var offersRecoveryCode = false
        var requests: [[String: Any]] { lock.withLock { _requests } }
        func record(_ body: [String: Any]) { lock.withLock { _requests.append(body) } }
        func sent(_ action: String) -> [[String: Any]] { requests.filter { $0["action"] as? String == action } }
    }

    private let server = Server()

    static let enrollMenu: [String: Any] = ["action": "action:enroll:phone:v1", "delivery_methods": ["text", "voice"]]
    static let verifySMS: [String: Any] = ["action": "action:verify:otp:v1", "channel": "sms", "identifier": "+1***99"]
    static let wrongCode = "000000"
    static let wrongPhone = "+10000000000"

    private static func needs(_ next: [[String: Any]], session: String, subReason: String? = nil)
        -> (status: Int, body: [String: Any]) {
        var body: [String: Any] = ["error": "insufficient_authorization", "auth_session": session, "next": next]
        if let subReason { body["error_description"] = subReason }
        return (403, body)
    }

    private static func denied(_ code: String, _ description: String) -> (status: Int, body: [String: Any]) {
        (403, ["error": code, "error_description": description])
    }

    /// The real Auth0.swift client over a server that offers to enroll a phone and answers each step.
    private func auth() -> EmbeddedAuth {
        let server = self.server
        MockURLProtocol.requestHandler = { request in
            let body = request.bodyFields
            server.record(body)
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else {
                switch body["action"] as? String {
                case nil: answer = Self.needs([Self.enrollMenu], session: "s1")
                case "action:enroll:phone:v1":
                    answer = body["phone"] as? String == Self.wrongPhone
                        ? Self.needs([Self.enrollMenu], session: "s1", subReason: "invalid_phone")
                        : Self.needs([Self.verifySMS], session: "s2")
                case "action:verify:otp:v1":
                    if body["otp"] as? String == Self.wrongCode {
                        answer = Self.needs([Self.verifySMS], session: "s2", subReason: "invalid_code")
                    } else if server.offersRecoveryCode {
                        answer = Self.needs([["action": "action:enroll:recovery-code:v1"]], session: "s3")
                    } else {
                        answer = (200, ["authorization_code": "code-1"])
                    }
                case "action:enroll:recovery-code:v1":
                    answer = Self.needs([["action": "action:confirm:recovery-code:v1", "new_code": "NEWCODE"]],
                                        session: "s4")
                case "action:confirm:recovery-code:v1": answer = (200, ["authorization_code": "code-2"])
                default: answer = Self.denied("invalid_request", "unexpected")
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

    /// The answer of a step that is a continuation, and its reason.
    private func continuation(_ step: () async throws -> Void) async throws
        -> (reason: EmbeddedAuthErrorReason.InsufficientAuthorization, actions: [NextAction]) {
        do {
            try await step()
        } catch let error as EmbeddedAuthError {
            if case let .insufficientAuthorization(reason, actions) = error.reason { return (reason, actions) }
            throw error
        }
        Issue.record("expected a continuation")
        return (.none, [])
    }

    private func authorize(_ auth: EmbeddedAuth, advertising: [EmbeddedCapability]? = nil) async throws
        -> [NextAction] {
        try await continuation {
            try await auth.authorize(connection: "db",
                                     capabilities: advertising ?? EmbeddedCapability.all,
                                     scope: "openid", audience: nil).start()
        }.actions
    }

    private static func channel(in actions: [NextAction]) -> OtpChannel? {
        for case let .verifyOTP(channel, _) in actions { return channel }
        return nil
    }

    // MARK: The menu

    @Test func theServerOffersToEnrollAPhone_withItsDeliveryMethods() async throws {
        let actions = try await authorize(auth())

        guard case let .enrollPhone(methods)? = actions.first else {
            Issue.record("expected enrollPhone, got \(actions)")
            return
        }
        #expect(methods == [.text, .voice])
    }

    @Test func theCapabilitiesAdvertisedAreWhatTheServerIsToldOnTheFirstRequest() async throws {
        _ = try await authorize(auth(), advertising: [.enrollPhone, .verifyOTP, .enrollRecoveryCode])

        let first = try #require(server.requests.first)
        let sent = try #require(first["capabilities"] as? [String])
        #expect(sent.contains("action:enroll:phone:v1"))
        #expect(sent.contains("action:enroll:recovery-code:v1"))
        #expect(!sent.contains("action:enroll:push:v1"))
    }

    // MARK: Sending the phone

    @Test func enrollPhone_sendsTheNumberAndTheDeliveryMethod_andAlwaysAnswersWithAContinuation() async throws {
        let auth = auth()
        _ = try await authorize(auth)

        let result = try await continuation {
            try await auth.enrollPhone("+15551230000", deliveryMethod: .text).start()
        }

        let sent = try #require(server.sent("action:enroll:phone:v1").first)
        #expect(sent["phone"] as? String == "+15551230000")
        #expect(sent["delivery_method"] as? String == "text")
        #expect(sent["auth_session"] as? String == "s1")
        #expect(Self.channel(in: result.actions) == .sms)
    }

    @Test func aNumberTheServerRejects_keepsTheFlowOpen_withTheMenuAgain() async throws {
        let auth = auth()
        _ = try await authorize(auth)

        let result = try await continuation {
            try await auth.enrollPhone(Self.wrongPhone, deliveryMethod: .text).start()
        }

        #expect(result.reason == .invalidPhone)
        guard case .enrollPhone? = result.actions.first else {
            Issue.record("the menu should come back")
            return
        }
        // Another number can be tried on the same session.
        let again = try await continuation { try await auth.enrollPhone("+15551230000", deliveryMethod: .text).start() }
        #expect(Self.channel(in: again.actions) == .sms)
    }

    // MARK: Reading the code back

    @Test func theRightCode_endsInCredentials() async throws {
        let auth = auth()
        _ = try await authorize(auth)
        _ = try await continuation { try await auth.enrollPhone("+15551230000", deliveryMethod: .text).start() }

        let credentials = try await auth.verifyOtp("123456", type: .oob).start()

        #expect(credentials.accessToken == "at-1")
        let sent = try #require(server.sent("action:verify:otp:v1").first)
        #expect(sent["otp"] as? String == "123456")
        #expect(sent["type"] as? String == "oob")
        #expect(sent["auth_session"] as? String == "s2")
    }

    @Test func aWrongCode_keepsTheFlowOpen_andTheNextTryCanSucceed() async throws {
        let auth = auth()
        _ = try await authorize(auth)
        _ = try await continuation { try await auth.enrollPhone("+15551230000", deliveryMethod: .text).start() }

        let wrong = try await continuation { _ = try await auth.verifyOtp(Self.wrongCode, type: .oob).start() }
        #expect(wrong.reason == .invalidCode)
        #expect(Self.channel(in: wrong.actions) == .sms)

        let credentials = try await auth.verifyOtp("123456", type: .oob).start()
        #expect(credentials.accessToken == "at-1")
    }

    // MARK: The recovery code that can follow

    @Test func whenTheTenantAsksForARecoveryCode_theRightCodeIsFollowedByIt_beforeCredentials() async throws {
        server.offersRecoveryCode = true
        let auth = auth()
        _ = try await authorize(auth)
        _ = try await continuation { try await auth.enrollPhone("+15551230000", deliveryMethod: .text).start() }

        let afterCode = try await continuation { _ = try await auth.verifyOtp("123456", type: .oob).start() }
        #expect(afterCode.actions.contains { if case .enrollRecoveryCode = $0 { true } else { false } })

        let shown = try await continuation { try await auth.enrollRecoveryCode().start() }
        let newCode = shown.actions.compactMap { action -> String? in
            if case let .confirmRecoveryCode(newCode) = action { return newCode }
            return nil
        }.first
        #expect(newCode == "NEWCODE")

        let credentials = try await auth.confirmRecoveryCode().start()
        #expect(credentials.accessToken == "at-1")
        #expect(server.sent("action:confirm:recovery-code:v1").first?["auth_session"] as? String == "s4")
    }
}
