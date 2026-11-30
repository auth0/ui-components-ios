import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// Less common paths of the sign-up with an email and a phone number: what the server leaves out of its menu, an Edit
/// that clears the optional phone, a sign-up that fails to open, and an account that already exists.
@MainActor
@Suite struct SignupMultipleIdentifierEdgeTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let emptyPhone = SignupIdentifierValue(kind: .phone, value: "")
    private let phoneIdentify = StubEmbeddedAuthClient.Call.identify("+15551234567", type: .phone)

    private func count(_ harness: SignupHarness, where matches: (StubEmbeddedAuthClient.Call) -> Bool) -> Int {
        harness.client.calls.filter(matches).count
    }

    private func isChallengePhone(_ call: StubEmbeddedAuthClient.Call) -> Bool {
        if case .challengePhone = call { return true } else { return false }
    }

    // MARK: What the server leaves out

    @Test func aHeldOptionalPhone_theServersListDoesntOffer_isLeftOut_andTheAccountIsCreated() async {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        harness.client.scripted.verifyOtpResults[0] = .failure(Fixtures.needs([Fixtures.confirmSignup]))
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step == .authenticated, "no Start over for a number nobody asked for")
        #expect(count(harness) { $0 == phoneIdentify } == 0)
        #expect(harness.client.calls.last == .confirmSignup)
    }

    // MARK: Clearing the optional phone

    @Test func clearingTheOptionalPhone_onItsCodeScreen_createsTheAccountWithoutABypass() async {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        guard case .collectCode = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        harness.sut.goBack()
        await harness.sut.send(.submitForm([email, emptyPhone]))

        #expect(harness.sut.step == .authenticated)
        #expect(!harness.sut.canBypassFailure)
        #expect(harness.client.calls.last == .confirmSignup)
        #expect(count(harness) { $0 == self.phoneIdentify } == 1, "the number isn't sent again")
    }

    // MARK: A sign-up that fails to open

    @Test func aFirstOpenThatFails_readsWhatTheSignupAsksFor_whenTriedAgain() async {
        let harness = SignupHarness(pair: .bothRequired)
        harness.client.scripted.authorizeResults.insert(Fixtures.network, at: 0)

        await harness.sut.send(.start)
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(!harness.sut.canBypassFailure)

        await harness.sut.send(.retry)

        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(form.fields.map(\.kind) == [.email, .phone])
        #expect(form.fields.map(\.isRequired) == [true, true])
    }

    // MARK: An account that already exists

    @Test func anExistingAccount_signedInAtTheEmailsCode_handsOverOnce_andEnds() async {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        harness.client.scripted.verifyOtpResults[0] = .success(Credentials(accessToken: "at"))
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.map(\.accessToken) == ["at"])
        #expect(!harness.client.calls.contains(.confirmSignup), "the server signed that user in")
        #expect(count(harness) { $0 == self.phoneIdentify } == 0)
        #expect(harness.sut.typed.isEmpty)
    }

    // MARK: A menu that no longer describes the server

    @Test func anExpiredPhoneCode_whoseSignupCantBeReopened_offersNoBypass() async {
        let harness = SignupHarness(pair: .emailOptionalPhoneRequired)
        let script = harness.client.scripted
        script.verifyOtpResults[0] = .failure(Fixtures.terminal("access_denied", description: "challenge_expired"))
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("111111"))
        guard case let .collectCode(code) = harness.sut.step, code.isExpired else {
            Issue.record("\(harness.sut.step)")
            return
        }
        script.authorizeResults = [Fixtures.network]

        await harness.sut.send(.resend)

        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.lastMenu == nil, "the menu described a sign-up the server dropped")
        #expect(!harness.sut.canBypassFailure)
        await harness.sut.send(.skip)
        #expect(!harness.client.calls.contains(.confirmSignup))
    }
}

/// The sign-up's interactor, without the coordinator.
@MainActor
@Suite struct Auth0SignupInteractorOpenTests {

    typealias Fixtures = EmbeddedAuthFixtures

    @Test func opening_forgetsWhatAnEarlierOpenRead() async throws {
        let client = SessionAwareEmbeddedAuthClient()
        let script = client.scripted
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: true, phone: false)]),
                                   Fixtures.needs([Fixtures.identifyEmail])]
        script.signupResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone])]
        let sut = Auth0SignupInteractor(client: client, credentialsDelivery: StubCredentialsDelivery(),
                                        connection: "db")
        _ = try await sut.open()
        #expect(sut.roles == SignupRoles(required: [.email], optional: [.phone]))

        await #expect(throws: SignupUnavailable()) { try await sut.open() }

        #expect(sut.roles == SignupRoles(required: []), "a failed open leaves no roles from the one before")
    }
}
