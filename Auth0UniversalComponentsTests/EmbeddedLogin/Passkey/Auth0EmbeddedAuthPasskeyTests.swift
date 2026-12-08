import Auth0
@testable import Auth0UniversalComponents
import Foundation
import Testing

/// The interactor's passkey sign-in: the offer from the first menu, a fresh one when it's gone, and the server's
/// answers. Against a client that ends the session as the SDK does.
@Suite
@MainActor
struct Auth0EmbeddedAuthPasskeyTests {

    private typealias Fix = EmbeddedAuthFixtures
    private typealias Pass = PasskeyFixtures

    private let client = SessionAwareEmbeddedAuthClient()
    private let store = StubCredentialsDelivery()

    private func makeSUT() -> Auth0EmbeddedAuthInteractor {
        Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: store, connection: "db")
    }

    /// Every sign-in opened offers an email and a passkey.
    private func offeringAPasskey(loops: Int = 3) {
        client.scripted.authorizeResults = Array(repeating: Fix.needs([Fix.identifyEmail, Pass.offer()]), count: loops)
    }

    private var authorizes: Int {
        client.calls.filter { if case .authorize = $0 { return true } else { return false } }.count
    }

    // MARK: The offer

    @Test func discovery_listsThePasskey() async throws {
        offeringAPasskey()
        let options = try await makeSUT().discover()
        #expect(options.contains(.passkey(connection: "db")))
    }

    @Test func theFirstMenusOffer_isUsedAsIs() async throws {
        offeringAPasskey()
        let sut = makeSUT()
        _ = try await sut.discover()

        #expect(try await sut.passkeyChallenge() == Pass.challenge)
        #expect(authorizes == 1, "nothing more was asked")
    }

    @Test func afterAnIdentifier_aNewSignInBringsAFreshOffer() async throws {
        offeringAPasskey()
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        let sut = makeSUT()
        _ = try await sut.discover()
        _ = try await sut.identify(connection: "db", identifier: .email("sarah.doe@atko.email"))

        #expect(try await sut.passkeyChallenge() == Pass.challenge)
        #expect(authorizes == 2)
    }

    @Test func aNewSignInWithoutAnOffer_meansNoPasskey() async throws {
        client.scripted.authorizeResults = [Fix.needs([Fix.identifyEmail, Pass.offer()]),
                                            Fix.needs([Fix.identifyEmail])]
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        let sut = makeSUT()
        _ = try await sut.discover()
        _ = try await sut.identify(connection: "db", identifier: .email("sarah.doe@atko.email"))

        #expect(try await sut.passkeyChallenge() == nil)
    }

    @Test func aSignInThatFailedToOpen_dropsTheOldOffer_andTheNextTapOpensAnother() async throws {
        // The SDK drops the session as soon as a new sign-in starts: the old offer can't be answered after that.
        let newOffer = Pass.offer(challenge: "bmV3")
        client.scripted.authorizeResults = [Fix.needs([Fix.identifyEmail, Pass.offer()]), Fix.network,
                                            Fix.needs([Fix.identifyEmail, newOffer])]
        let sut = makeSUT()
        _ = try await sut.discover()
        await #expect(throws: (any Error).self) { try await sut.discover() }
        #expect(!client.hasSession)

        let challenge = try await sut.passkeyChallenge()

        #expect(authorizes == 3, "a new sign-in, not the dead one's offer")
        #expect(challenge?.challenge == Data("new".utf8))
        #expect(challenge != Pass.challenge)
    }

    @Test func aFreshOfferThatFailedToOpen_leavesNoOfferBehind() async throws {
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        client.scripted.authorizeResults = [Fix.needs([Fix.identifyEmail, Pass.offer()]), Fix.network,
                                            Fix.needs([Fix.identifyEmail, Pass.offer(challenge: "bmV3")])]
        let sut = makeSUT()
        _ = try await sut.discover()
        _ = try await sut.identify(connection: "db", identifier: .email("sarah.doe@atko.email"))
        await #expect(throws: AuthFailure.passkeyConnectionLost) { try await sut.passkeyChallenge() }

        #expect(try await sut.passkeyChallenge()?.challenge == Data("new".utf8))
        #expect(authorizes == 3)
    }

    @Test func aLostConnectionFetchingAFreshOffer_isTheButtonsToShow_butOtherFailuresAreNot() async throws {
        client.scripted.authorizeResults = [Fix.needs([Fix.identifyEmail, Pass.offer()]), Fix.network,
                                            Fix.terminal("access_denied", description: "denied")]
        client.scripted.verifyPasskeyResults = [.failure(Fix.network)]
        let sut = makeSUT()
        _ = try await sut.discover()
        await #expect(throws: AuthFailure.passkeyConnectionLost) { try await sut.verifyPasskey(Pass.assertion) }

        await #expect(throws: AuthFailure.passkeyConnectionLost) { try await sut.passkeyChallenge() }
        await #expect(throws: Auth0EmbeddedAuthError.self) { try await sut.passkeyChallenge() }
    }

    @Test func discovery_stillReadsALostConnectionAsAnyStepDoes() async throws {
        client.scripted.authorizeResults = [Fix.network]
        await #expect(throws: Auth0EmbeddedAuthError.self) { try await makeSUT().discover() }
    }

    // MARK: The answer

    @Test func anAcceptedPasskey_handsTheCredentialsToTheApp() async throws {
        offeringAPasskey()
        client.scripted.verifyPasskeyResults = [.success(Credentials(accessToken: "pk"))]
        let sut = makeSUT()
        _ = try await sut.discover()

        #expect(try await sut.verifyPasskey(Pass.assertion) == .authenticated)
        #expect(store.delivered.map(\.accessToken) == ["pk"])
    }

    @Test func aPasskeyThenMFA_handsOverTheSameSignIn() async throws {
        offeringAPasskey()
        client.scripted.verifyPasskeyResults = [.failure(Fix.needs([Fix.verifyTOTP]))]
        let sut = makeSUT()
        _ = try await sut.discover()

        guard case let .additionalStepRequired(context) = try await sut.verifyPasskey(Pass.assertion) else {
            Issue.record("expected the additional step")
            return
        }
        #expect(context.nextActions == Pass.nextActions([Fix.verifyTOTP]))
        #expect(store.delivered.isEmpty)
    }

    @Test func anUnverifiedPasskey_isShown_andTheNewOfferIsUsedNext() async throws {
        offeringAPasskey()
        let newOffer = Pass.offer(challenge: "bmV3")
        client.scripted.verifyPasskeyResults = [.failure(Pass.rejected(next: [Fix.identifyEmail, newOffer])),
                                                .success(Credentials())]
        let sut = makeSUT()
        _ = try await sut.discover()

        await #expect(throws: AuthFailure.passkeyFailed) { try await sut.verifyPasskey(Pass.assertion) }
        #expect(try await sut.passkeyChallenge()?.challenge == Data("new".utf8))
        #expect(authorizes == 1, "the rejection carried the next offer")
        #expect(try await sut.verifyPasskey(Pass.assertion) == .authenticated)
    }

    @Test func aChallenge_isNeverAnsweredTwice() async throws {
        offeringAPasskey()
        client.scripted.verifyPasskeyResults = [.failure(Fix.network)]
        let sut = makeSUT()
        _ = try await sut.discover()

        await #expect(throws: AuthFailure.passkeyConnectionLost) { try await sut.verifyPasskey(Pass.assertion) }
        _ = try await sut.passkeyChallenge()
        #expect(authorizes == 2, "a lost connection gets a fresh challenge, not the old one again")
    }

    @Test func aPasskeyTheSDKCantSend_keepsTheSignIn() async throws {
        offeringAPasskey()
        client.scripted.verifyPasskeyResults = [.failure(Pass.invalidInput)]
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        let sut = makeSUT()
        _ = try await sut.discover()

        await #expect(throws: AuthFailure.passkeyFailed) { try await sut.verifyPasskey(Pass.assertion) }
        #expect(client.hasSession)
        _ = try await sut.identify(connection: "db", identifier: .email("sarah.doe@atko.email"))
        #expect(authorizes == 1, "the email goes on the same sign-in")
    }

    @Test func aRefusedPasskey_endsTheSignIn() async throws {
        offeringAPasskey()
        client.scripted.verifyPasskeyResults = [.failure(Fix.terminal("access_denied", description: "denied"))]
        let sut = makeSUT()
        _ = try await sut.discover()

        await #expect(throws: Auth0EmbeddedAuthError.self) { try await sut.verifyPasskey(Pass.assertion) }
        #expect(!client.hasSession)
    }

    // MARK: What is advertised

    @Test func aPasskey_isAdvertisedOnlyWhenOffered() {
        #expect(LiveEmbeddedAuthClient.capabilities(adding: [], passkey: true).contains(.verifyPasskey)
                == LiveEmbeddedAuthClient.supportsPasskeys)
        #expect(!LiveEmbeddedAuthClient.capabilities(adding: [], passkey: false).contains(.verifyPasskey))
        #expect(!LiveEmbeddedAuthClient.capabilities(adding: []).contains(.verifyPasskey))
    }
}
