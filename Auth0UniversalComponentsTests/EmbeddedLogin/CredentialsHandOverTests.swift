@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// The SDK keeps no credentials: a finished sign-in goes to the app's closure, once, and a refusal ends the sign-in.
@Suite
@MainActor
struct CredentialsHandOverTests {

    private typealias Fix = EmbeddedAuthFixtures

    private struct Refused: Error, Equatable {}

    private let email = "sudhanshu.vohra@okta.com"
    private let client = StubEmbeddedAuthClient()

    // MARK: The hand-over

    @Test func deliver_givesTheCredentialsToTheHandler() throws {
        var received: [String] = []
        let sut = CredentialsHandOver { received.append($0.accessToken) }

        try sut.deliver(credentials: Credentials(accessToken: "at"))

        #expect(received == ["at"])
    }

    /// The view swaps the closure on every render; a hand-over after that reaches the new one.
    @Test func aReplacedHandler_isTheOneThatIsCalled() throws {
        var first = 0
        var second = 0
        let sut = CredentialsHandOver { _ in first += 1 }
        sut.handler = { _ in second += 1 }

        try sut.deliver(credentials: Credentials())

        #expect(first == 0)
        #expect(second == 1)
    }

    @Test func aThrowingHandler_failsTheDelivery() {
        let sut = CredentialsHandOver { _ in throw Refused() }

        #expect(throws: Refused()) { try sut.deliver(credentials: Credentials()) }
    }

    // MARK: Delivering once

    @Test func aHandOverThatDeliversOnce_refusesASecondDelivery() throws {
        var calls = 0
        let sut = CredentialsHandOver({ _ in calls += 1 }, deliversOnce: true)

        try sut.deliver(credentials: Credentials(accessToken: "first"))

        #expect(throws: CredentialsNotSavedError()) { try sut.deliver(credentials: Credentials(accessToken: "second")) }
        #expect(calls == 1, "the app's closure isn't called a second time")
    }

    @Test func aRefusalByTheApp_doesNotUseUpTheOneDelivery() throws {
        var refuse = true
        var received: [String] = []
        let sut = CredentialsHandOver({ credentials in
            if refuse { throw Refused() }
            received.append(credentials.accessToken)
        }, deliversOnce: true)

        #expect(throws: Refused()) { try sut.deliver(credentials: Credentials(accessToken: "first")) }
        refuse = false
        try sut.deliver(credentials: Credentials(accessToken: "second"))

        #expect(received == ["second"])
    }

    /// The login's hand-over isn't limited: an app can keep the view and sign in again.
    @Test func byDefault_everyDeliveryReachesTheApp() throws {
        var calls = 0
        let sut = CredentialsHandOver { _ in calls += 1 }

        try sut.deliver(credentials: Credentials())
        try sut.deliver(credentials: Credentials())

        #expect(calls == 2)
    }

    // MARK: A sign-up opened from the login

    @Test func aSignupHandOver_deliversToTheLoginsCurrentClosure() throws {
        var received: [String] = []
        let login = CredentialsHandOver { received.append("login:\($0.accessToken)") }
        let signup = login.forSignup()

        try signup.deliver(credentials: Credentials(accessToken: "at"))

        #expect(received == ["login:at"])
    }

    @Test func aSignupHandOver_refusesASecondDelivery() throws {
        var count = 0
        let login = CredentialsHandOver { _ in count += 1 }
        let signup = login.forSignup()

        try signup.deliver(credentials: Credentials(accessToken: "first"))
        #expect(throws: CredentialsNotSavedError.self) {
            try signup.deliver(credentials: Credentials(accessToken: "second"))
        }
        #expect(count == 1)
        // The login's own hand-over still delivers: only the sign-up's is once only.
        try login.deliver(credentials: Credentials(accessToken: "login"))
        #expect(count == 2)
    }

    @Test func aSignupHandOver_forwardsAccountCreated_toTheLogin() {
        var created = 0
        let login = CredentialsHandOver { _ in }
        login.onAccountCreated = { created += 1 }

        login.forSignup().accountCreated()

        #expect(created == 1)
    }

    /// The view replaces the login's closures on every render, after the sign-up's hand-over was made.
    @Test func aSignupHandOver_usesClosuresTheAppReplacedAfterItWasMade() throws {
        var calls: [String] = []
        let login = CredentialsHandOver { _ in calls.append("old handler") }
        login.onAccountCreated = { calls.append("old created") }
        let signup = login.forSignup()

        login.handler = { _ in calls.append("new handler") }
        login.onAccountCreated = { calls.append("new created") }
        try signup.deliver(credentials: Credentials(accessToken: "at"))
        signup.accountCreated()

        #expect(calls == ["new handler", "new created"])
    }

    // MARK: The email-code sign-in

    private func signIn(through handOver: CredentialsHandOver) async -> LoginFlowCoordinator {
        client.authorizeResults = [Fix.needs([Fix.identifyEmail])]
        client.identifyResults = [Fix.needs([Fix.challengeEmail])]
        client.challengeEmailResults = [Fix.needs([Fix.verifyEmail])]
        client.verifyOtpResults = [.success(Credentials(accessToken: "at"))]
        let interactor = Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: handOver, connection: "email")
        let sut = LoginFlowCoordinator(interactor: interactor)
        await sut.send(.start)
        await sut.send(.submitIdentifier(.email(email)))
        await sut.send(.submitOTP(code: "111111"))
        return sut
    }

    @Test func anEmailCodeSignIn_handsTheCredentialsToTheApp_once() async {
        var received: [String] = []
        let sut = await signIn(through: CredentialsHandOver { received.append($0.accessToken) })

        #expect(received == ["at"])
        #expect(sut.step == .authenticated)
    }

    @Test func whenTheAppRefuses_theEmailCodeSignInDoesNotComplete() async {
        var calls = 0
        let sut = await signIn(through: CredentialsHandOver { _ in
            calls += 1
            throw Refused()
        })

        #expect(calls == 1)
        #expect(sut.step != .authenticated)
    }
}
