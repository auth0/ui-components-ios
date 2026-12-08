import Auth0
import CryptoKit
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// Since Auth0.swift 4.0.0-beta.5 every embedded sign-in uses PKCE. Against the real Auth0.swift client, with only the
/// network stubbed: the opening authorize sends a challenge, the token exchange sends the verifier that matches it, and
/// a new sign-in gets a new pair.
@MainActor
@Suite(.serialized, .mockNetwork)
struct EmbeddedLoginPKCEWireTests {

    /// What the stubbed server was sent, in order.
    final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var _authorizes: [[String: Any]] = []
        private var _tokens: [[String: Any]] = []

        var authorizes: [[String: Any]] { lock.withLock { _authorizes } }
        var tokens: [[String: Any]] { lock.withLock { _tokens } }
        func recordAuthorize(_ body: [String: Any]) { lock.withLock { _authorizes.append(body) } }
        func recordToken(_ body: [String: Any]) { lock.withLock { _tokens.append(body) } }
    }

    private let server = Server()
    private let email = LoginIdentifier.email("sarah.doe@example.com")

    private static func needs(_ next: [[String: Any]], session: String) -> (status: Int, body: [String: Any]) {
        (403, ["error": "insufficient_authorization", "auth_session": session, "next": next])
    }

    /// A coordinator over the real SDK client, talking to a server that offers an email code.
    private func login() -> LoginFlowCoordinator {
        let server = self.server
        MockURLProtocol.requestHandler = { request in
            let body = request.bodyFields
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                server.recordToken(body)
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else {
                switch body["action"] as? String {
                case nil:
                    server.recordAuthorize(body)
                    answer = Self.needs([["action": "action:identify:email:v1"]], session: "s1")
                case "action:identify:email:v1":
                    answer = Self.needs([["action": "action:challenge:email:v1", "index": 0,
                                          "identifier": "s***@example.com"]], session: "s2")
                case "action:challenge:email:v1":
                    answer = Self.needs([["action": "action:verify:otp:v1", "channel": "email"]], session: "s3")
                default:
                    answer = (200, ["authorization_code": "code-1"])
                }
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
        let interactor = Auth0EmbeddedAuthInteractor(client: LiveEmbeddedAuthClient(auth: auth),
                                                     credentialsDelivery: CredentialsHandOver { _ in },
                                                     connection: "email")
        return LoginFlowCoordinator(interactor: interactor)
    }

    /// The S256 challenge for `verifier`: base64url of its SHA-256, without padding.
    private static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: Tests

    @Test func theTokenExchange_sendsTheVerifierOfTheChallengeTheSignInOpenedWith() async throws {
        let sut = login()
        await sut.send(.start)
        await sut.send(.submitIdentifier(email))
        await sut.send(.submitOTP(code: "123456"))

        #expect(sut.step == .authenticated)
        let authorize = try #require(server.authorizes.first)
        #expect(authorize["code_challenge_method"] as? String == "S256")
        let challenge = try #require(authorize["code_challenge"] as? String)
        let verifier = try #require(server.tokens.first?["code_verifier"] as? String)
        #expect(Self.challenge(for: verifier) == challenge)
    }

    @Test func aNewSignIn_sendsANewChallenge() async throws {
        let sut = login()
        await sut.send(.start)
        await sut.send(.restart)

        let challenges = server.authorizes.compactMap { $0["code_challenge"] as? String }
        #expect(challenges.count == 2)
        #expect(Set(challenges).count == 2, "each sign-in has its own pair")
    }
}
