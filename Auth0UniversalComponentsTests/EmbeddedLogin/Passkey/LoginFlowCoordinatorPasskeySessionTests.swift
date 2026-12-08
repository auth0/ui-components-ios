import Auth0
@testable import Auth0UniversalComponents
import Foundation
import Testing

/// Trying the passkey again, with the real interactor over a client that ends the session as the SDK does: only a
/// continuation or a network error keeps it, so a retry that would land on a dead sign-in fails here as on a device.
@Suite
@MainActor
struct LoginFlowCoordinatorPasskeySessionTests {

    private typealias Fix = EmbeddedAuthFixtures
    private typealias Pass = PasskeyFixtures

    private let client = SessionAwareEmbeddedAuthClient()
    private let store = StubCredentialsDelivery()
    private let sheet = ScriptedPasskeyAuthorizer()

    /// Each sign-in opened offers an email and a passkey, unless `opening` says otherwise.
    private func login(opening: [Error?]? = nil, additionalStep: AdditionalStepProviding? = nil)
        async -> LoginFlowCoordinator {
        client.scripted.authorizeResults = opening ?? Array(repeating: Fix.needs([Fix.identifyEmail, Pass.offer()]),
                                                            count: 4)
        let interactor = Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: store, connection: "db")
        let sut = LoginFlowCoordinator(interactor: interactor, additionalStep: additionalStep, passkeyAuthorizer: sheet)
        await sut.send(.start)
        return sut
    }

    private var menu: Error { Fix.needs([Fix.identifyEmail, Pass.offer()]) }

    private var authorizes: Int {
        client.calls.filter { if case .authorize = $0 { return true } else { return false } }.count
    }

    private var verifies: Int { client.calls.filter { $0 == .verifyPasskey }.count }

    // MARK: Tapping again

    @Test func afterAClosedSheet_theNextTapUsesTheSameOffer() async {
        sheet.outcomes = [.cancelled, .assertion(Pass.assertion)]
        client.scripted.verifyPasskeyResults = [.success(Credentials(accessToken: "pk"))]
        let sut = await login()

        await sut.send(.usePasskey)
        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
        #expect(authorizes == 1, "the offer was never answered, so it still stands")
        #expect(store.delivered.map(\.accessToken) == ["pk"])
    }

    @Test func afterTheSheetFailed_theNextTapUsesTheSameOffer() async {
        sheet.outcomes = [.failed, .assertion(Pass.assertion)]
        let sut = await login()

        await sut.send(.usePasskey)
        #expect(sut.inputError == .passkeyFailed)
        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
        #expect(authorizes == 1)
    }

    @Test func afterALostConnection_theNextTapOpensANewSignIn() async {
        client.scripted.verifyPasskeyResults = [.failure(Fix.network), .success(Credentials())]
        let sut = await login()

        await sut.send(.usePasskey)
        #expect(sut.inputError == .passkeyConnectionLost)
        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
        #expect(authorizes == 2, "the answered challenge isn't sent again")
        #expect(verifies == 2)
    }

    @Test func aLostConnectionFetchingTheNewChallenge_staysOnTheFirstScreen() async {
        client.scripted.verifyPasskeyResults = [.failure(Fix.network), .success(Credentials())]
        let sut = await login(opening: [menu, Fix.network, menu])

        await sut.send(.usePasskey)
        await sut.send(.usePasskey)

        #expect(sut.step == .collectOTPIdentifier(.email), "inline, as after the sheet")
        #expect(sut.inputError == .passkeyConnectionLost)
        #expect(sut.passkey.isAvailable)
        await sut.send(.usePasskey)
        #expect(sut.step == .authenticated)
        #expect(authorizes == 3)
    }

    @Test func aRefusalOpeningTheNewChallenge_goesFullScreen_andTryAgainStartsOver() async {
        client.scripted.verifyPasskeyResults = [.failure(Fix.network)]
        let sut = await login(opening: [menu, Fix.terminal("access_denied", description: "denied"), menu])

        await sut.send(.usePasskey)
        await sut.send(.usePasskey)
        guard case .failed = sut.step else { Issue.record("\(sut.step)"); return }

        await sut.send(.retry)

        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(sut.passkey.isAvailable)
        #expect(authorizes == 3)
    }

    // MARK: The sign-in stays as it was

    @Test func aClosedSheet_leavesTheSignIn_soAnEmailGoesOnIt() async {
        sheet.outcomes = [.cancelled]
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        client.scripted.challengeEmailResults = [Fix.needs([Fix.verifyEmail])]
        let sut = await login()

        await sut.send(.usePasskey)
        await sut.send(.submitIdentifier(.email("sarah.doe@atko.email")))

        guard case .collectOTPCode = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(client.hasSession)
        #expect(authorizes == 1, "the email went on the same sign-in")
    }

    @Test func afterBackFromMfaWithARequestInFlight_thePasskeyWaits_thenOpensANewSignIn() async {
        let provider = ScriptedAdditionalStepProvider()
        client.scripted.verifyPasskeyResults = [.failure(Fix.needs([Fix.verifyTOTP])), .success(Credentials())]
        let sut = await login(additionalStep: provider)
        await sut.send(.usePasskey)
        #expect(sut.step == .additionalStep)
        let mfa = provider.last
        mfa.holdsCancel = true
        sut.goBack()

        let tap = Task { await sut.send(.usePasskey) }
        while mfa.log.last != "cancelAndWait" { await Task.yield() }
        #expect(authorizes == 1, "nothing goes on the client while MFA's request is on it")
        #expect(sheet.requested.count == 1)

        mfa.releaseCancel()
        await tap.value

        #expect(authorizes == 2)
        #expect(sheet.requested.count == 2)
        #expect(sut.step == .authenticated)
    }
}
