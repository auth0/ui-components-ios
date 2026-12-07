import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// A sign-up with a password against the real Auth0.swift client, with only the network stubbed: what goes on the wire,
/// and what the SDK makes of the server's answers (the password requirement it fills in, the session it rotates).
@MainActor
@Suite(.serialized, .mockNetwork)
struct SignupPasswordWireTests {

    /// What the stubbed server was sent, in order.
    final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [[String: Any]] = []
        /// Answers for the confirmation, one per request; the last one repeats.
        var confirmAnswers: [(status: Int, body: [String: Any])] = []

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

    private static let rules: [String: Any] = ["min_length": 8, "character_types": ["lowercase", "number"]]

    private static func needs(_ next: [[String: Any]], session: String, subReason: String? = nil)
        -> (status: Int, body: [String: Any]) {
        var body: [String: Any] = ["error": "insufficient_authorization", "auth_session": session, "next": next]
        if let subReason { body["error_description"] = subReason }
        return (403, body)
    }

    /// A coordinator over the real SDK client, talking to a server that offers an email sign-up that collects a
    /// password (`required` or not).
    private func signup(passwordRequired: Bool) -> (SignupFlowCoordinator, () -> [Credentials]) {
        let server = self.server
        if server.confirmAnswers.isEmpty { server.confirmAnswers = [(200, ["authorization_code": "code-1"])] }
        MockURLProtocol.requestHandler = { request in
            let body = Self.body(of: request)
            server.record(body)
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else {
                switch body["action"] as? String {
                case nil:
                    answer = Self.needs([["action": "action:signup:v1", "identifiers": ["email": ["required": true]],
                                          "authentication_methods": ["password": ["required": passwordRequired]]]],
                                        session: "s1")
                case "action:signup:v1":
                    answer = Self.needs([["action": "action:identify:email:v1"]], session: "s2")
                case "action:identify:email:v1":
                    answer = Self.needs([["action": "action:challenge:email:v1", "index": 0,
                                          "identifier": "s***@example.com"],
                                         ["action": "action:identify:email:v1"]], session: "s3")
                case "action:challenge:email:v1":
                    answer = Self.needs([["action": "action:verify:otp:v1", "channel": "email"]], session: "s4")
                case "action:verify:otp:v1":
                    answer = Self.needs([["action": "action:signup:confirm:v1",
                                          "password_complexity_options": Self.rules]], session: "s5")
                default:
                    answer = server.nextConfirmAnswer()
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
        final class Box { var credentials: [Credentials] = [] }
        let box = Box()
        let handOver = CredentialsHandOver { box.credentials.append($0) }
        let interactor = Auth0SignupInteractor(
            client: LiveEmbeddedAuthClient(auth: auth, capabilities: Auth0SignupInteractor.capabilities),
            credentialsDelivery: handOver, connection: "db")
        return (SignupFlowCoordinator(interactor: interactor), { box.credentials })
    }

    private func toThePasswordScreen(_ sut: SignupFlowCoordinator) async {
        await sut.send(.start)
        await sut.send(.submitIdentifier(SignupHarness.email))
        await sut.send(.submitCode("123456"))
    }

    private static func body(of request: URLRequest) -> [String: Any] {
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var bytes = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                bytes.append(buffer, count: count)
            }
            data = bytes
        }
        guard let data, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    // MARK: Tests

    @Test func aRequiredPassword_goesInTheConfirmation_andTheAccountIsCreated() async throws {
        let (sut, credentials) = signup(passwordRequired: true)
        await toThePasswordScreen(sut)
        guard case let .collectPassword(step) = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(step.isRequired)
        #expect(step.rules.rules == [.minLength(8), .characters(.lowercase), .characters(.number)])

        await sut.send(.submitPassword("sunrise42"))

        #expect(sut.step == .authenticated)
        let confirmation = try #require(server.confirmations.first)
        #expect(confirmation["password"] as? String == "sunrise42")
        #expect(confirmation["auth_session"] as? String == "s5")
        #expect(credentials().map(\.accessToken) == ["at-1"])
    }

    @Test func anOptionalPasswordLeftOut_sendsNoPassword() async throws {
        let (sut, credentials) = signup(passwordRequired: false)
        await toThePasswordScreen(sut)
        guard case let .collectPassword(step) = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(!step.isRequired)

        await sut.send(.continueWithoutPassword)

        #expect(sut.step == .authenticated)
        let confirmation = try #require(server.confirmations.first)
        #expect(confirmation["password"] == nil, "no password key at all")
        #expect(credentials().count == 1)
    }

    @Test func aRejectedPassword_isTriedAgain_onTheRotatedSession() async throws {
        server.confirmAnswers = [
            Self.needs([["action": "action:signup:confirm:v1", "password_complexity_options": Self.rules]],
                       session: "s6", subReason: "invalid_password"),
            (200, ["authorization_code": "code-2"])
        ]
        let (sut, credentials) = signup(passwordRequired: true)
        await toThePasswordScreen(sut)

        await sut.send(.submitPassword("password1"))
        #expect(sut.inputError == .invalidPassword)
        guard case .collectPassword = sut.step else { Issue.record("\(sut.step)"); return }

        await sut.send(.submitPassword("sunrise42"))

        #expect(sut.step == .authenticated)
        #expect(server.confirmations.map { $0["password"] as? String } == ["password1", "sunrise42"])
        #expect(server.confirmations.map { $0["auth_session"] as? String } == ["s5", "s6"])
        #expect(credentials().count == 1)
    }
}
