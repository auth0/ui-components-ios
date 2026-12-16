import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The enrollment steps through this SDK's own client (`LiveEmbeddedAuthClient`) over the real Auth0.swift 4.0.0-beta.6
/// client, with only the network stubbed: the menu the server offers, the phone sent, the code read back, the recovery
/// code that can follow, and the failures. A swapped or dropped argument in the client's wrappers shows here, and so
/// does a change in Auth0.swift.
@MainActor
@Suite(.serialized, .mockNetwork)
struct EmbeddedEnrollWireTests {

    private typealias Server = EmbeddedWireServer

    private static let enrollMenu: [String: Any] = ["action": "action:enroll:phone:v1",
                                                    "delivery_methods": ["text", "voice"]]
    private static let verifySMS: [String: Any] = ["action": "action:verify:otp:v1", "channel": "sms",
                                                   "identifier": "+1***99"]
    private static let wrongCode = "000000"
    private static let wrongPhone = "+10000000000"
    private static let goodPhone = "+15551230000"

    private let server = Server()

    /// This SDK's client over a server that offers to enroll a phone and answers each step. A right code is followed
    /// by a recovery code when the server's `recovery` flag is set.
    private func client(advertising: [EmbeddedCapability]? = nil) -> LiveEmbeddedAuthClient {
        let server = self.server
        let auth = server.auth { body in
            switch body["action"] as? String {
            case nil: return Server.needs([Self.enrollMenu], session: "s1")
            case "action:enroll:phone:v1":
                return body["phone"] as? String == Self.wrongPhone
                    ? Server.needs([Self.enrollMenu], session: "s1", subReason: "invalid_phone")
                    : Server.needs([Self.verifySMS], session: "s2")
            case "action:verify:otp:v1":
                if body["otp"] as? String == Self.wrongCode {
                    return Server.needs([Self.verifySMS], session: "s2", subReason: "invalid_code")
                }
                return server.isSet("recovery") ? Server.needs([["action": "action:enroll:recovery-code:v1"]],
                                                               session: "s3")
                                                : (200, ["authorization_code": "code-1"])
            case "action:enroll:recovery-code:v1":
                return Server.needs([["action": "action:confirm:recovery-code:v1", "new_code": "NEWCODE"]],
                                    session: "s4")
            case "action:confirm:recovery-code:v1": return (200, ["authorization_code": "code-2"])
            default: return Server.denied("invalid_request", "unexpected")
            }
        }
        return LiveEmbeddedAuthClient(auth: auth, capabilities: advertising ?? EmbeddedCapability.all)
    }

    /// The answer of a step that goes on, and the reason it gives.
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

    private func started(_ client: LiveEmbeddedAuthClient) async throws -> [NextAction] {
        try await continuation { try await client.authorize(connection: "db") }.actions
    }

    private static func channel(in actions: [NextAction]) -> OtpChannel? {
        for case let .verifyOTP(channel, _) in actions { return channel }
        return nil
    }

    // MARK: The menu

    @Test func theServerOffersToEnrollAPhone_withItsDeliveryMethods() async throws {
        let actions = try await started(client())

        guard case let .enrollPhone(methods)? = actions.first else {
            Issue.record("expected enrollPhone, got \(actions)")
            return
        }
        #expect(methods == [.text, .voice])
    }

    @Test func theCapabilitiesAdvertised_areWhatTheServerIsToldOnTheFirstRequest() async throws {
        _ = try await started(client(advertising: [.enrollPhone, .verifyOTP, .enrollRecoveryCode]))

        let first = try #require(server.requests.first)
        let sent = try #require(first["capabilities"] as? [String])
        #expect(sent.contains("action:enroll:phone:v1"))
        #expect(sent.contains("action:enroll:recovery-code:v1"))
        #expect(!sent.contains("action:enroll:push:v1"))
    }

    // MARK: Sending the phone

    @Test(arguments: [(PhoneDeliveryMethod.text, "text"), (.voice, "voice")])
    func enrollPhone_sendsTheNumberAndTheDeliveryMethodItWasGiven(method: PhoneDeliveryMethod,
                                                                  wire: String) async throws {
        let client = client()
        _ = try await started(client)

        let result = try await continuation { try await client.enrollPhone(Self.goodPhone, deliveryMethod: method) }

        let sent = try #require(server.sent("action:enroll:phone:v1").first)
        #expect(sent["phone"] as? String == Self.goodPhone)
        #expect(sent["delivery_method"] as? String == wire)
        #expect(sent["auth_session"] as? String == "s1")
        #expect(Self.channel(in: result.actions) == .sms, "it always answers with the code to read next")
    }

    @Test func aNumberTheServerRejects_keepsTheFlowOpen_withTheMenuAgain() async throws {
        let client = client()
        _ = try await started(client)

        let result = try await continuation { try await client.enrollPhone(Self.wrongPhone, deliveryMethod: .text) }

        #expect(result.reason == .invalidPhone)
        guard case .enrollPhone? = result.actions.first else {
            Issue.record("the menu should come back")
            return
        }
        // Another number can be tried on the same session.
        let again = try await continuation { try await client.enrollPhone(Self.goodPhone, deliveryMethod: .text) }
        #expect(Self.channel(in: again.actions) == .sms)
    }

    // MARK: Reading the code back

    @Test func theRightCode_endsInCredentials() async throws {
        let client = client()
        _ = try await started(client)
        _ = try await continuation { try await client.enrollPhone(Self.goodPhone, deliveryMethod: .text) }

        let credentials = try await client.verifyOtp("123456", type: .oob)

        #expect(credentials.accessToken == "at-1")
        let sent = try #require(server.sent("action:verify:otp:v1").first)
        #expect(sent["otp"] as? String == "123456")
        #expect(sent["type"] as? String == "oob")
        #expect(sent["auth_session"] as? String == "s2")
    }

    @Test func aWrongCode_keepsTheFlowOpen_andTheNextTryCanSucceed() async throws {
        let client = client()
        _ = try await started(client)
        _ = try await continuation { try await client.enrollPhone(Self.goodPhone, deliveryMethod: .text) }

        let wrong = try await continuation { _ = try await client.verifyOtp(Self.wrongCode, type: .oob) }
        #expect(wrong.reason == .invalidCode)
        #expect(Self.channel(in: wrong.actions) == .sms)

        let credentials = try await client.verifyOtp("123456", type: .oob)
        #expect(credentials.accessToken == "at-1")
    }

    // MARK: The recovery code that can follow

    @Test func whenTheTenantAsksForARecoveryCode_theRightCodeIsFollowedByIt_beforeCredentials() async throws {
        server.set("recovery")
        let client = client()
        _ = try await started(client)
        _ = try await continuation { try await client.enrollPhone(Self.goodPhone, deliveryMethod: .text) }

        let afterCode = try await continuation { _ = try await client.verifyOtp("123456", type: .oob) }
        #expect(afterCode.actions.contains { if case .enrollRecoveryCode = $0 { true } else { false } })

        let shown = try await continuation { try await client.enrollRecoveryCode() }
        let newCode = shown.actions.compactMap { action -> String? in
            if case let .confirmRecoveryCode(newCode) = action { return newCode }
            return nil
        }.first
        #expect(newCode == "NEWCODE")

        let credentials = try await client.confirmRecoveryCode()
        #expect(credentials.accessToken == "at-1")
        #expect(server.sent("action:confirm:recovery-code:v1").first?["auth_session"] as? String == "s4")
    }
}
