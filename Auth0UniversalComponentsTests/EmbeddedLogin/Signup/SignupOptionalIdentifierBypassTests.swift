import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// When the optional identifier fails after the required one is verified, the user is never stuck: the account can be
/// created without it. Not offered for a required identifier, for a failure that ended the sign-up, or while the
/// account itself is what failed.
@MainActor
@Suite struct SignupOptionalIdentifierBypassTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let phoneIdentify = StubEmbeddedAuthClient.Call.identify("+15551234567", type: .phone)

    private func count(_ harness: SignupHarness, where matches: (StubEmbeddedAuthClient.Call) -> Bool) -> Int {
        harness.client.calls.filter(matches).count
    }

    private func isVerify(_ call: StubEmbeddedAuthClient.Call) -> Bool {
        if case .verifyOtp = call { return true } else { return false }
    }

    private func isChallengePhone(_ call: StubEmbeddedAuthClient.Call) -> Bool {
        if case .challengePhone = call { return true } else { return false }
    }

    /// Email required, phone optional, up to the phone failing in one of the ways the tests give it.
    private func harness(_ pair: SignupHarness.Pair = .emailRequiredPhoneOptional) async -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        await harness.sut.send(.start)
        return harness
    }

    private func expectFailed(_ harness: SignupHarness, canRetry: Bool = true) {
        guard case .failed(_, let retryable) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(retryable == canRetry)
    }

    /// The bypass isn't offered, and asking for it does nothing.
    private func expectNoBypass(_ harness: SignupHarness) async {
        let screen = harness.sut.step
        let confirms = count(harness) { $0 == .confirmSignup }
        #expect(!harness.sut.canBypassFailure)
        await harness.sut.send(.skip)
        #expect(harness.sut.step == screen)
        #expect(count(harness) { $0 == .confirmSignup } == confirms)
    }

    // MARK: An optional phone the server turns down

    @Test func anOptionalPhoneTheServerRejects_canBeLeftOutFromTheForm() async {
        let harness = await harness()
        harness.client.scripted.identifyResults[1] = Fixtures.needs([Fixtures.identifyPhone, Fixtures.confirmSignup],
                                                                    subReason: "invalid_phone")
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(form.fields.map(\.error) == [nil, .invalidPhone])
        #expect(form.fields.map(\.isLocked) == [true, false])

        await harness.sut.send(.submitForm([email]))    // Skip for now on the form

        #expect(harness.sut.step == .authenticated)
        #expect(count(harness) { $0 == phoneIdentify } == 1, "the number isn't sent again")
        #expect(count(harness) { $0 == .confirmSignup } == 1)
    }

    // MARK: A failure on the optional phone

    @Test func aLostConnectionIdentifyingTheOptionalPhone_canBeBypassed() async {
        let harness = await harness()
        harness.client.scripted.identifyResults[1] = Fixtures.network
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))
        expectFailed(harness)
        #expect(harness.sut.canBypassFailure)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.count == 1)
        #expect(count(harness) { $0 == .confirmSignup } == 1)
        #expect(count(harness, where: isChallengePhone) == 0, "the number never got a code")
    }

    @Test func aLostConnectionSendingTheOptionalPhonesCode_canBeBypassed() async {
        let harness = await harness()
        let script = harness.client.scripted
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone, methods: ["text"])
        script.identifyResults[1] = Fixtures.needs([challenge, Fixtures.identifyPhone, Fixtures.confirmSignup])
        script.challengePhoneResults = [Fixtures.network]
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))
        expectFailed(harness)
        #expect(harness.sut.canBypassFailure)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(count(harness) { $0 == .confirmSignup } == 1)
        #expect(count(harness, where: isVerify) == 1, "only the email was verified")
    }

    @Test func aLostConnectionVerifyingTheOptionalPhonesCode_canBeBypassed() async {
        let harness = await harness()
        harness.client.scripted.verifyOtpResults[1] = .failure(Fixtures.network)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))
        expectFailed(harness)
        #expect(harness.sut.canBypassFailure)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(count(harness) { $0 == .confirmSignup } == 1)
    }

    @Test func theBypass_isAnsweredByTheNextRequest_andGoneAfterTryAgain() async {
        let harness = await harness()
        let script = harness.client.scripted
        script.identifyResults[1] = Fixtures.network
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone)
        script.identifyResults.append(Fixtures.needs([challenge, Fixtures.identifyPhone, Fixtures.confirmSignup]))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.sut.canBypassFailure)

        await harness.sut.send(.retry)

        #expect(!harness.sut.canBypassFailure)
        guard case .chooseDelivery = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
    }

    // MARK: Where it isn't offered

    /// The server offers to create the account here, so what holds the bypass back is that the phone is required.
    @Test func bothRequired_aFailureOnThePhone_isNotBypassed() async {
        let harness = await harness(.bothRequired)
        harness.client.scripted.verifyOtpResults[0] = .failure(Fixtures.needs([Fixtures.identifyPhone,
                                                                              Fixtures.confirmSignup]))
        harness.client.scripted.identifyResults[1] = Fixtures.network
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        expectFailed(harness)

        await expectNoBypass(harness)
    }

    @Test func aFailureVerifyingTheRequiredEmail_isNotBypassed() async {
        let harness = await harness()
        harness.client.scripted.verifyOtpResults[0] = .failure(Fixtures.network)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        expectFailed(harness)

        await expectNoBypass(harness)
    }

    @Test func aFailureThatEndsTheSignup_onTheOptionalPhone_isNotBypassed() async {
        let harness = await harness()
        harness.client.scripted.verifyOtpResults[1] = .failure(
            Fixtures.terminal("access_denied", description: "too_many_wrong_otp_attempts"))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))
        expectFailed(harness, canRetry: false)

        await expectNoBypass(harness)
    }

    @Test func aSingleIdentifierSignup_isNeverBypassed() async {
        let harness = SignupHarness()
        harness.client.scripted.identifyResults = [Fixtures.network]
        await harness.sut.send(.start)
        await harness.sut.send(.submitIdentifier(email))
        expectFailed(harness)

        await expectNoBypass(harness)
    }

    // MARK: After the bypass

    @Test func aLostConnectionCreatingTheAccount_afterTheBypass_isRetriedWithoutAnotherBypass() async {
        let harness = await harness()
        let script = harness.client.scripted
        script.identifyResults[1] = Fixtures.network
        script.confirmSignupResults = [.failure(Fixtures.network), .success(Credentials())]
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))

        await harness.sut.send(.skip)
        expectFailed(harness)
        #expect(!harness.sut.canBypassFailure, "the account is what failed")

        await harness.sut.send(.retry)

        #expect(harness.sut.step == .authenticated)
        #expect(count(harness) { $0 == .confirmSignup } == 2)
        #expect(count(harness, where: isVerify) == 1)
    }
}
