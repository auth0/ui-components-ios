import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// A sign-up whose connection offers a passkey, over `SessionAwareEmbeddedAuthClient` (the SDK ends the session on
/// every failure but a continuation, a network error or its own input check), following the PRD: Scenario 19 has an
/// optional passkey and no password, 20 a required password with an optional passkey, 21 both optional. One
/// credential per account, and a passkey never replaces a required password.
@MainActor
struct SignupPasskeyFlowTests {
    typealias Fixtures = EmbeddedAuthFixtures

    /// The sign-up offer, with the password and the passkey each required, optional (`false`) or absent (`nil`).
    nonisolated static func offer(password: Bool?, passkey: Bool?) -> [String: Any] {
        var methods: [String: Any] = [:]
        if let password { methods["password"] = ["required": password] }
        if let passkey { methods["passkey"] = ["required": passkey] }
        return ["action": "action:signup:v1", "identifiers": ["email": ["required": true]],
                "authentication_methods": methods]
    }

    nonisolated static func confirm(password: Bool = true, passkey: [String: Any]? = options()) -> [String: Any] {
        var entry: [String: Any] = ["action": "action:signup:confirm:v1"]
        if password { entry["password_complexity_options"] = ["min_length": 8, "character_types": ["number"]] }
        if let passkey { entry["authn_params_public_key"] = passkey }
        return entry
    }

    nonisolated static func options(challenge: String = "Y2hhbGxlbmdlLTE") -> [String: Any] {
        PasskeySignupAPIWireTests.creationOptions(challenge: challenge)
    }

    /// The server didn't accept the passkey; `next` is what it offers now.
    nonisolated static func rejected(next: [[String: Any]]) -> EmbeddedAuthError {
        Fixtures.needs(next, subReason: "passkey_registration_failed")
    }

    struct Setup {
        let harness: SignupHarness
        let sheet: ScriptedPasskeyAuthorizer
        var sut: SignupFlowCoordinator { harness.sut }
        var script: StubEmbeddedAuthClient { harness.client.scripted }
    }

    /// An email sign-up up to its last step. `optedIn` is an app that set up passkeys.
    func toTheLastStep(password: Bool? = true, passkey: Bool? = false, confirm: [String: Any]? = nil,
                       optedIn: Bool = true) async -> Setup {
        let sheet = ScriptedPasskeyAuthorizer()
        let harness = SignupHarness(passkeys: optedIn ? sheet : nil)
        let script = harness.client.scripted
        script.authorizeResults = [Fixtures.needs([Self.offer(password: password, passkey: passkey)])]
        script.verifyOtpResults = [.failure(Fixtures.needs([confirm ?? Self.confirm(password: password != nil)]))]
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
        return Setup(harness: harness, sheet: sheet)
    }

    func passwordStep(_ step: SignupStep) -> SignupPasswordStep? {
        if case let .collectPassword(passwordStep) = step { return passwordStep }
        return nil
    }

    func passkeyStep(_ step: SignupStep) -> SignupPasskeyStep? {
        if case let .createPasskey(passkeyStep) = step { return passkeyStep }
        return nil
    }

    // MARK: Scenario 19: passkey optional, no password

    @Test func scenario19_thePasskeyScreen_comesAfterTheCode() async throws {
        let setup = await toTheLastStep(password: nil, passkey: false)

        let step = try #require(passkeyStep(setup.sut.step))
        #expect(!step.isRequired)
        #expect(step.afterPassword == nil)
        #expect(step.account == SignupHarness.email)
        #expect(step.passkey?.relyingPartyID == "auth.example.com")
        #expect(step.passkey?.userName == "sarah.doe@example.com")
    }

    @Test func scenario19_aPasskey_createsTheAccount() async throws {
        let setup = await toTheLastStep(password: nil, passkey: false)

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.map(\.challenge) == [Data("challenge-1".utf8)])
        #expect(setup.script.confirmedPasskeys == [PasskeyFixtures.registration])
        #expect(setup.script.confirmedPasswords.isEmpty)
        #expect(setup.harness.delivered.credentials.count == 1)
        #expect(setup.harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func scenario19_continueWithoutAPasskey_createsTheAccountWithNeither() async throws {
        let setup = await toTheLastStep(password: nil, passkey: false)

        await setup.sut.send(.continueWithoutPasskey)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil])
        #expect(setup.sheet.registrationsRequested.isEmpty)
    }

    // MARK: Scenario 20: password required, passkey optional

    @Test func scenario20_onlyThePassword_noPasskeyIsOffered() async throws {
        let setup = await toTheLastStep(password: true, passkey: false)

        let step = try #require(passwordStep(setup.sut.step))
        #expect(step.isRequired)
        await setup.sut.send(.createPasskey)
        await setup.sut.send(.continueWithoutPassword)
        #expect(passwordStep(setup.sut.step) != nil)
        #expect(setup.sheet.registrationsRequested.isEmpty)

        await setup.sut.send(.submitPassword("sunrise42"))

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == ["sunrise42"])
        #expect(setup.script.confirmedPasskeys.isEmpty)
    }

    // MARK: Scenario 21: both optional

    @Test func scenario21_onlyAPassword() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        #expect(passwordStep(setup.sut.step)?.isRequired == false)

        await setup.sut.send(.submitPassword("sunrise42"))

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == ["sunrise42"])
        #expect(setup.sheet.registrationsRequested.isEmpty)
    }

    @Test func scenario21_continueWithoutPassword_offersThePasskey() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        let password = try #require(passwordStep(setup.sut.step))

        await setup.sut.send(.continueWithoutPassword)

        let step = try #require(passkeyStep(setup.sut.step))
        #expect(step.afterPassword == password)
        #expect(!step.isRequired)
        #expect(setup.script.confirmedPasswords.isEmpty, "nothing is sent yet")
    }

    @Test func scenario21_onlyAPasskey() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        await setup.sut.send(.continueWithoutPassword)

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasskeys.count == 1)
        #expect(setup.script.confirmedPasswords.isEmpty)
    }

    @Test func scenario21_neither() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        await setup.sut.send(.continueWithoutPassword)

        await setup.sut.send(.continueWithoutPasskey)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil])
        #expect(setup.script.confirmedPasskeys.isEmpty)
    }

    @Test func scenario21_backFromThePasskey_returnsToThePassword() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        let password = setup.sut.step
        await setup.sut.send(.continueWithoutPassword)

        #expect(setup.sut.goBack() == .movedBack)

        #expect(setup.sut.step == password)
    }

    // MARK: The sheet

    @Test func closingTheSheet_saysSo_andTryAgainShowsItAgain() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.sheet.registrationOutcomes = [.cancelled, .registration(PasskeyFixtures.registration)]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyNotCreated)
        #expect(passkeyStep(setup.sut.step)?.passkey != nil)
        #expect(setup.script.confirmedPasskeys.isEmpty)
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
    }

    @Test func aSheetThatCantRun_saysSo_andTheSkipStillWorks() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.sheet.registrationOutcomes = [.failed]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyNotCreated)
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.sut.step == .authenticated)
    }

    @Test func theScreenGoingAway_whileTheSheetIsUp_sendsNothing() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.sheet.holds = true
        let tap = Task { await setup.sut.send(.createPasskey) }
        await setup.sheet.untilShowing()

        tap.cancel()
        setup.sheet.release()
        await tap.value

        #expect(setup.script.confirmedPasskeys.isEmpty)
        #expect(setup.harness.delivered.credentials.isEmpty)
    }

    @Test func cancelPasskey_closesTheSheet() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.sheet.holds = true
        let tap = Task { await setup.sut.send(.createPasskey) }
        await setup.sheet.untilShowing()

        setup.sut.cancelPasskey()
        await tap.value

        #expect(setup.sheet.cancels == 1)
        #expect(setup.script.confirmedPasskeys.isEmpty)
    }

    // MARK: An app that hasn't set up passkeys

    @Test func notOptedIn_scenario19_createsTheAccountAtOnce() async throws {
        let setup = await toTheLastStep(password: nil, passkey: false, optedIn: false)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil])
    }

    @Test func notOptedIn_scenario21_theSkipCreatesTheAccountAtOnce() async throws {
        let setup = await toTheLastStep(password: false, passkey: false, optedIn: false)

        await setup.sut.send(.continueWithoutPassword)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.isEmpty)
    }

    @Test func notOptedIn_aRequiredPasskey_isUnavailable() async throws {
        let setup = await toTheLastStep(passkey: true, optedIn: false)

        #expect(setup.sut.step == .unavailable)
    }

    @Test func anOfferWithNoKeyThisDeviceCanCreate_isLeftOut() async throws {
        var rsaOnly = Self.options()
        rsaOnly["pubKeyCredParams"] = [["type": "public-key", "alg": -257]]
        let setup = await toTheLastStep(password: nil, confirm: Self.confirm(password: false, passkey: rsaOnly))

        #expect(setup.sut.step == .authenticated)
    }

    // MARK: Back and privacy

    @Test func back_fromThePasskeyScreen_thenContinue_returnsToIt() async throws {
        let setup = await toTheLastStep(password: nil)
        let before = setup.sut.step

        #expect(setup.sut.goBack() == .movedBack)
        #expect(setup.sut.step == .collectIdentifier(.email))
        await setup.sut.send(.submitIdentifier(SignupHarness.email))

        #expect(setup.sut.step == before)
    }

    @Test func theChallengeAndThePasskey_printNothingSecret() throws {
        let challenge = SignupPasskeyChallenge(relyingPartyID: "auth.example.com", challenge: Data("secret".utf8),
                                               userID: Data("user".utf8), userName: "sarah.doe@example.com")
        #expect(!"\(challenge)".contains("secret"))
        #expect(!String(reflecting: challenge).contains("sarah"))
        #expect("\(PasskeyFixtures.registration)" == "PasskeyRegistration(<redacted>)")
        #expect(Mirror(reflecting: PasskeyFixtures.registration).children.isEmpty)
    }
}
