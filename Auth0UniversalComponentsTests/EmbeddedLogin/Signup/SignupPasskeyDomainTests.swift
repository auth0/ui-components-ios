import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The sign-up's passkey domain on its own: the offer read from the server's menu, what an app that hasn't set up
/// passkeys sees, and the interactor's answer to a passkey, over `SessionAwareEmbeddedAuthClient`.
@MainActor
struct SignupPasskeyDomainTests {
    typealias Fixtures = EmbeddedAuthFixtures
    typealias API = PasskeySignupAPIWireTests

    static let registration = PasskeyRegistration(credentialID: Data([9, 8, 7]), clientDataJSON: Data("{}".utf8),
                                                  attestationObject: Data([6, 5]), attachment: .platform)

    private static func menu(_ entries: [[String: Any]]) -> SignupMenu {
        SignupMenu(PasskeyFixtures.nextActions(entries))
    }

    // MARK: The offer

    @Test func theOffer_isReadAsTheSheetNeedsIt() throws {
        let challenge = try #require(Self.menu([API.confirmEntry()]).passkey)
        #expect(challenge.relyingPartyID == "auth.example.com")
        #expect(challenge.challenge == Data("signup-challenge-1".utf8))
        #expect(challenge.userID == Data("user-handle-1".utf8))
        #expect(challenge.userName == "sarah.doe@example.com")
        #expect(challenge.userDisplayName == "sarah.doe@example.com")
        #expect(challenge.userVerification == .preferred)
    }

    @Test(arguments: [("required", PasskeyChallenge.UserVerification.required), ("discouraged", .discouraged),
                      ("preferred", .preferred)])
    func eachUserVerification_isPassedOn(raw: String, expected: PasskeyChallenge.UserVerification) throws {
        var options = API.creationOptions()
        options["authenticatorSelection"] = ["residentKey": "required", "userVerification": raw]
        #expect(Self.menu([API.confirmEntry(passkey: options)]).passkey?.userVerification == expected)
    }

    @Test func noUserVerification_isPreferred() {
        var options = API.creationOptions()
        options["authenticatorSelection"] = ["residentKey": "required"]
        #expect(Self.menu([API.confirmEntry(passkey: options)]).passkey?.userVerification == .preferred)
    }

    @Test func anOfferWithoutES256_isLeftOut_becauseThisDeviceCantCreateIt() {
        var options = API.creationOptions()
        options["pubKeyCredParams"] = [["type": "public-key", "alg": -257], ["type": "public-key", "alg": -8]]
        #expect(Self.menu([API.confirmEntry(passkey: options)]).passkey == nil)
    }

    @Test func thePassword_andThePasskey_areReadApart() {
        let both = Self.menu([API.confirmEntry()])
        #expect(both.password != nil && both.passkey != nil && both.canConfirm)
        let passkeyOnly = Self.menu([API.confirmEntry(password: false)])
        #expect(passkeyOnly.password == nil && passkeyOnly.passkey != nil)
        let passwordOnly = Self.menu([API.confirmEntry(passkey: nil)])
        #expect(passwordOnly.password != nil && passwordOnly.passkey == nil)
    }

    @Test func withoutPasskey_dropsOnlyThePasskey() {
        let menu = Self.menu([API.confirmEntry()])
        let dropped = menu.withoutPasskey()
        #expect(dropped.passkey == nil)
        #expect(dropped.password == menu.password && dropped.canConfirm)
    }

    @Test func aRequiredPasskey_isSupported_onlyWhenPasskeysCanBeCreated() {
        let offer = SignupOffer([SignupIdentifier(type: .email, isRequired: true)], passkey: .required)
        #expect(!offer.isSupported())
        #expect(offer.isSupported(creatingPasskeys: true))
        let optional = SignupOffer([SignupIdentifier(type: .email, isRequired: true)], passkey: .optional)
        #expect(optional.isSupported())
    }

    @Test func theRoles_holdThePasskeyRequirement() {
        let roles = SignupRoles([SignupIdentifier(type: .email, isRequired: true)], password: .required,
                                passkey: .optional)
        #expect(roles.password == .required)
        #expect(roles.passkey == .optional)
    }

    // MARK: The interactor

    private struct Setup {
        let sut: Auth0SignupInteractor
        let client: SessionAwareEmbeddedAuthClient
        let delivered: StubCredentialsDelivery
        var script: StubEmbeddedAuthClient { client.scripted }
    }

    /// An interactor whose sign-up is open and whose last menu offers `confirm`.
    private func opened(createsPasskeys: Bool = true, confirm: [String: Any] = API.confirmEntry(password: false))
        async throws -> (Setup, SignupMenu) {
        let client = SessionAwareEmbeddedAuthClient()
        let delivered = StubCredentialsDelivery()
        let sut = Auth0SignupInteractor(client: client, credentialsDelivery: delivered, connection: "db",
                                        createsPasskeys: createsPasskeys)
        client.scripted.authorizeResults = [Fixtures.needs([API.signupOffer(password: nil, passkey: false)])]
        client.scripted.signupResults = [Fixtures.needs([confirm])]
        let menu = try await sut.open()
        return (Setup(sut: sut, client: client, delivered: delivered), menu)
    }

    @Test func anAppThatSetUpPasskeys_seesTheOffer() async throws {
        let (_, menu) = try await opened()
        #expect(menu.passkey != nil)
    }

    @Test func anAppThatHasnt_neverSeesTheOffer() async throws {
        let (_, menu) = try await opened(createsPasskeys: false)
        #expect(menu.passkey == nil)
        #expect(menu.canConfirm)
    }

    @Test func anAppThatHasnt_findsARequiredPasskeyUnavailable() async throws {
        let client = SessionAwareEmbeddedAuthClient()
        let sut = Auth0SignupInteractor(client: client, credentialsDelivery: StubCredentialsDelivery(),
                                        connection: "db")
        client.scripted.authorizeResults = [Fixtures.needs([API.signupOffer(password: nil, passkey: true)])]

        await #expect(throws: SignupUnavailable.self) { _ = try await sut.open() }
    }

    @Test func anAcceptedPasskey_createsTheAccount_andTellsTheApp() async throws {
        let (setup, _) = try await opened()

        let next = try await setup.sut.confirm(passkey: Self.registration)

        #expect(next == nil)
        #expect(setup.script.confirmedPasskeys == [Self.registration])
        #expect(setup.delivered.delivered.count == 1)
        #expect(setup.delivered.accountsCreated == 1)
    }

    @Test func aRejectedPasskey_answersWithTheServersNewMenu() async throws {
        let (setup, _) = try await opened()
        let newOffer = API.confirmEntry(password: false,
                                        passkey: API.creationOptions(challenge: "c2lnbnVwLWNoYWxsZW5nZS0y"))
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.needs([newOffer],
                                                                           subReason: "passkey_registration_failed"))]

        let next = try #require(try await setup.sut.confirm(passkey: Self.registration))

        #expect(next.passkey?.challenge == Data("signup-challenge-2".utf8))
        #expect(setup.delivered.delivered.isEmpty)
        #expect(setup.client.hasSession, "the sign-up stays open")
    }

    @Test func aPasskeyTheSDKCantSend_isNotCreated_andKeepsTheSession() async throws {
        let (setup, _) = try await opened()
        setup.script.confirmSignupPasskeyResults = [.failure(PasskeyFixtures.invalidInput)]

        await #expect(throws: SignupFailure.passkeyNotCreated) {
            _ = try await setup.sut.confirm(passkey: Self.registration)
        }
        #expect(setup.client.hasSession)
    }

    @Test func noAnswer_makesThePasskeyUnavailable() async throws {
        let (setup, _) = try await opened()
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.network)]

        await #expect(throws: SignupFailure.passkeyUnavailable) {
            _ = try await setup.sut.confirm(passkey: Self.registration)
        }
    }

    @Test func aSecondFactorAfterThePasskey_ends() async throws {
        let (setup, _) = try await opened()
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.needs([Fixtures.verifyTOTP]))]

        await #expect(throws: SignupFailure.ended) {
            _ = try await setup.sut.confirm(passkey: Self.registration)
        }
        #expect(setup.delivered.delivered.isEmpty)
    }

    @Test func aDenial_endsTheSignup() async throws {
        let (setup, _) = try await opened()
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.terminal("access_denied", description: "denied"))]

        await #expect(throws: SignupFailure.denied(serverText: nil)) {
            _ = try await setup.sut.confirm(passkey: Self.registration)
        }
    }

    @Test func credentialsTheAppCantSave_endTheSignup() async throws {
        let (setup, _) = try await opened()
        setup.delivered.error = CredentialsNotSavedError()

        await #expect(throws: CredentialsNotSavedError.self) {
            _ = try await setup.sut.confirm(passkey: Self.registration)
        }
        #expect(setup.delivered.accountsCreated == 0)
    }

    // MARK: Privacy

    @Test func theChallengeAndThePasskey_printNothingSecret() {
        let challenge = SignupPasskeyChallenge(relyingPartyID: "auth.example.com", challenge: Data("secret".utf8),
                                               userID: Data("user".utf8), userName: "sarah.doe@example.com")
        #expect("\(challenge)" == "SignupPasskeyChallenge(relyingPartyID: auth.example.com, challenge: <redacted>)")
        #expect(!String(reflecting: challenge).contains("sarah"))
        #expect(Mirror(reflecting: challenge).children.map(\.label) == ["relyingPartyID"])
        #expect("\(Self.registration)" == "PasskeyRegistration(<redacted>)")
        #expect(String(reflecting: Self.registration) == "PasskeyRegistration(<redacted>)")
        #expect(Mirror(reflecting: Self.registration).children.isEmpty)
    }
}
