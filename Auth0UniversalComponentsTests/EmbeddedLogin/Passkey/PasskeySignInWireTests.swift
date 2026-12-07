import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// A passkey sign-in against the real Auth0.swift client, with only the network and the system sheet stubbed: the offer
/// it reads, what it sends for the passkey, and the credentials it hands to the app.
@MainActor
@Suite(.serialized, .mockNetwork)
struct PasskeySignInWireTests {

    final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [[String: Any]] = []
        var verifyAnswers: [(status: Int, body: [String: Any])] = [(200, ["authorization_code": "code-1"])]

        var requests: [[String: Any]] { lock.withLock { _requests } }
        func record(_ body: [String: Any]) { lock.withLock { _requests.append(body) } }
        func nextVerifyAnswer() -> (status: Int, body: [String: Any]) {
            lock.withLock { verifyAnswers.count > 1 ? verifyAnswers.removeFirst() : verifyAnswers[0] }
        }
        var passkeyAnswers: [[String: Any]] {
            requests.filter { $0["action"] as? String == "action:verify:passkey:v1" }
        }
    }

    private let server = Server()
    private let sheet = ScriptedPasskeyAuthorizer()

    private static func needs(_ next: [[String: Any]], session: String, subReason: String? = nil)
        -> (status: Int, body: [String: Any]) {
        var body: [String: Any] = ["error": "insufficient_authorization", "auth_session": session, "next": next]
        if let subReason { body["error_description"] = subReason }
        return (403, body)
    }

    private func login() -> (LoginFlowCoordinator, () -> [Credentials]) {
        let server = self.server
        MockURLProtocol.requestHandler = { request in
            let body = request.bodyFields
            server.record(body)
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else if body["action"] as? String == "action:verify:passkey:v1" {
                answer = server.nextVerifyAnswer()
            } else {
                answer = Self.needs([["action": "action:identify:email:v1"], PasskeyFixtures.offer()], session: "s1")
            }
            let data = try JSONSerialization.data(withJSONObject: answer.body)
            let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil,
                                           headerFields: ["Content-Type": "application/json"])!
            return (response, data)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let auth = Auth0.embeddedAuth(clientId: "CLIENT", domain: "tenant.example.com",
                                      session: URLSession(configuration: config))
        final class Box { var credentials: [Credentials] = [] }
        let box = Box()
        let client = LiveEmbeddedAuthClient(
            auth: auth, capabilities: LiveEmbeddedAuthClient.capabilities(adding: [], passkey: true))
        let handOver = CredentialsHandOver { box.credentials.append($0) }
        let interactor = Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: handOver, connection: "db")
        return (LoginFlowCoordinator(interactor: interactor, passkeyAuthorizer: sheet), { box.credentials })
    }

    @Test func thePasskey_isAdvertised_offered_sent_andSignsIn() async throws {
        let (sut, credentials) = login()
        await sut.send(.start)
        let authorize = try #require(server.requests.first)
        #expect((authorize["capabilities"] as? [String])?.contains("action:verify:passkey:v1") == true)
        #expect(sut.passkey.isAvailable)

        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
        #expect(sheet.requested == [PasskeyFixtures.challenge])
        let sent = try #require(server.passkeyAnswers.first)
        #expect(sent["auth_session"] as? String == "s1")
        let response = try #require((sent["authn_response"] as? [String: Any])?["response"] as? [String: Any])
        #expect(response["userHandle"] as? String == "BAU", "base64url of the user ID")
        #expect(response["signature"] as? String == "Bw")
        #expect(credentials().map(\.accessToken) == ["at-1"])
    }

    @Test func anUnverifiedPasskey_isShown_andTheNextTapUsesTheNewOffer() async throws {
        server.verifyAnswers = [
            Self.needs([["action": "action:identify:email:v1"], PasskeyFixtures.offer(challenge: "bmV3")],
                       session: "s2", subReason: "invalid_passkey"),
            (200, ["authorization_code": "code-2"])
        ]
        let (sut, credentials) = login()
        await sut.send(.start)

        await sut.send(.usePasskey)
        #expect(sut.inputError == .passkeyFailed)

        await sut.send(.usePasskey)
        #expect(sut.step == .authenticated)
        #expect(sheet.requested.map(\.challenge) == [PasskeyFixtures.challengeBytes, Data("new".utf8)])
        #expect(server.passkeyAnswers.map { $0["auth_session"] as? String } == ["s1", "s2"])
        #expect(credentials().count == 1)
    }

    @Test func aPasskeyWithoutAUserHandle_sendsNothing_andKeepsTheSignIn() async throws {
        sheet.outcomes = [.assertion(PasskeyAssertion(credentialID: Data([1]), userID: nil, clientDataJSON: Data([2]),
                                                      authenticatorData: Data([3]), signature: Data([4]),
                                                      attachment: .platform))]
        let (sut, _) = login()
        await sut.send(.start)

        await sut.send(.usePasskey)

        #expect(sut.inputError == .passkeyFailed)
        #expect(server.passkeyAnswers.isEmpty, "the SDK's own check stopped it")
    }
}
