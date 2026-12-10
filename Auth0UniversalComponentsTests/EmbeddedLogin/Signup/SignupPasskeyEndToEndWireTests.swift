import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The sign-up flow end to end over the real Auth0.swift client, with only the network and the system sheet stubbed:
/// what the screens are given, and what goes on the wire.
@MainActor
@Suite(.serialized, .mockNetwork)
struct SignupPasskeyEndToEndWireTests {
    typealias API = PasskeySignupAPIWireTests

    private let server = API.Server()

    private func signup(password: Bool?, optedIn: Bool = true) -> (SignupFlowCoordinator, ScriptedPasskeyAuthorizer) {
        let server = self.server
        let offer = API.signupOffer(password: password, passkey: false)
        let confirm = API.confirmEntry(password: password != nil)
        MockURLProtocol.requestHandler = { request in
            let body = request.bodyFields
            server.record(body)
            let answer: (status: Int, body: [String: Any])
            if request.url?.path.hasSuffix("oauth/token") == true {
                answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])
            } else {
                switch body["action"] as? String {
                case nil: answer = API.needs([offer], session: "s1")
                case "action:signup:v1": answer = API.needs([["action": "action:identify:email:v1"]], session: "s2")
                case "action:identify:email:v1":
                    answer = API.needs([["action": "action:challenge:email:v1", "index": 0,
                                         "identifier": "s***@example.com"]], session: "s3")
                case "action:challenge:email:v1":
                    answer = API.needs([["action": "action:verify:otp:v1", "channel": "email"]], session: "s4")
                case "action:verify:otp:v1": answer = API.needs([confirm], session: "s5")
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
        let auth = Auth0.embeddedAuth(clientId: "CLIENT", domain: "auth.example.com",
                                      session: URLSession(configuration: config))
        let sheet = ScriptedPasskeyAuthorizer()
        let interactor = Auth0SignupInteractor(
            client: LiveEmbeddedAuthClient(auth: auth, capabilities: Auth0SignupInteractor.capabilities),
            credentialsDelivery: CredentialsHandOver { _ in }, connection: "db", createsPasskeys: optedIn)
        return (SignupFlowCoordinator(interactor: interactor, passkeyAuthorizer: optedIn ? sheet : nil), sheet)
    }

    private func toTheLastStep(_ sut: SignupFlowCoordinator) async {
        await sut.send(.start)
        await sut.send(.submitIdentifier(SignupHarness.email))
        await sut.send(.submitCode("123456"))
    }

    @Test func scenario19_aPasskeyCreatesTheAccount_overTheWire() async throws {
        let (sut, sheet) = signup(password: nil)
        await toTheLastStep(sut)
        guard case let .createPasskey(step) = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(step.passkey?.challenge == Data("signup-challenge-1".utf8))

        await sut.send(.createPasskey)

        #expect(sut.step == .authenticated)
        #expect(sheet.registrationsRequested.first?.relyingPartyID == "auth.example.com")
        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] == nil)
        let passkey = try #require(sent["passkey"] as? [String: Any])
        #expect(passkey["id"] as? String == Data([9, 8, 7]).base64URLEncoded)
    }

    @Test func scenario20_thePasswordGoesOut_andNoPasskeyIsOffered() async throws {
        let (sut, sheet) = signup(password: true)
        await toTheLastStep(sut)
        guard case let .collectPassword(step) = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(step.isRequired)

        await sut.send(.submitPassword("sunrise42"))

        #expect(sut.step == .authenticated)
        #expect(sheet.registrationsRequested.isEmpty)
        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] as? String == "sunrise42" && sent["passkey"] == nil)
    }

    @Test func scenario21_onlyAPasskey_overTheWire() async throws {
        let (sut, _) = signup(password: false)
        await toTheLastStep(sut)
        await sut.send(.continueWithoutPassword)
        guard case .createPasskey = sut.step else { Issue.record("\(sut.step)"); return }

        await sut.send(.createPasskey)

        #expect(sut.step == .authenticated)
        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] == nil && sent["passkey"] != nil)
        #expect(server.confirmations.count == 1, "one credential, one confirmation")
    }

    @Test func scenario21_neither_overTheWire() async throws {
        let (sut, _) = signup(password: false)
        await toTheLastStep(sut)
        await sut.send(.continueWithoutPassword)

        await sut.send(.continueWithoutPasskey)

        #expect(sut.step == .authenticated)
        let sent = try #require(server.confirmations.first)
        #expect(sent["password"] == nil && sent["passkey"] == nil)
    }

    @Test func aRejectedPasskey_theNextOneGoesOutOnTheRotatedSession() async throws {
        server.confirmAnswers = [
            API.needs([API.confirmEntry(password: false,
                                        passkey: API.creationOptions(challenge: "c2lnbnVwLWNoYWxsZW5nZS0y"))],
                      session: "s6", subReason: "passkey_registration_failed"),
            (200, ["authorization_code": "code-2"])
        ]
        let (sut, sheet) = signup(password: nil)
        await toTheLastStep(sut)

        await sut.send(.createPasskey)
        #expect(sut.inputError == .passkeyNotCreated)
        await sut.send(.createPasskey)

        #expect(sut.step == .authenticated)
        #expect(sheet.registrationsRequested.map(\.challenge)
            == [Data("signup-challenge-1".utf8), Data("signup-challenge-2".utf8)])
        #expect(server.confirmations.map { $0["auth_session"] as? String } == ["s5", "s6"])
    }

    @Test func notOptedIn_noPassword_theAccountIsCreatedAtOnce() async throws {
        let (sut, _) = signup(password: nil, optedIn: false)
        await toTheLastStep(sut)

        #expect(sut.step == .authenticated)
        #expect(server.confirmations.first?["passkey"] == nil)
    }
}

private extension Data {
    var base64URLEncoded: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
