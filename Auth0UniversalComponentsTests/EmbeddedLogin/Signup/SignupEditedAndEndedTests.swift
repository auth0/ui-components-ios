import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// An Edit that reached the server cancelled the code the user had, and a sign-up that ends leaves nothing typed.
@MainActor
@Suite struct SignupEditedAndEndedTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let otherEmail = SignupIdentifierValue(kind: .email, value: "sarah@example.com")
    private let emailIdentify = StubEmbeddedAuthClient.Call.identify("sarah.doe@example.com", type: .email)

    private func count(_ harness: SignupHarness, of call: StubEmbeddedAuthClient.Call) -> Int {
        harness.client.calls.filter { $0 == call }.count
    }

    /// The email's code is on screen, Edit has taken the user back to the form, and the phone waits.
    private func editing() async -> SignupHarness {
        let harness = SignupHarness(pair: .bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        harness.sut.goBack()
        return harness
    }

    private var emailMenu: EmbeddedAuthError {
        Fixtures.needs([Fixtures.challengeEmail, Fixtures.identifyEmail, Fixtures.identifyPhone])
    }

    private var emailCodeSent: EmbeddedAuthError {
        Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail, Fixtures.identifyEmail, Fixtures.identifyPhone])
    }

    // MARK: A reverted Edit

    @Test func anEditTheServerRejects_thenTheOldEmailTypedBack_isSentAgain() async {
        let harness = await editing()
        let script = harness.client.scripted
        script.identifyResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone],
                                                 subReason: "invalid_email"), emailMenu]
        script.challengeEmailResults = [emailCodeSent]

        await harness.sut.send(.submitForm([otherEmail, phone]))
        #expect(harness.sut.inputError == .invalidEmail)
        #expect(harness.sut.sent.isEmpty, "the server no longer holds the first email's code")
        #expect(harness.sut.leftStep == nil)

        await harness.sut.send(.submitForm([email, phone]))

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == email)
        #expect(count(harness, of: emailIdentify) == 2, "a new code was asked for, not the dead screen brought back")
        #expect(count(harness, of: .challengeEmail(index: 1)) == 2)
    }

    @Test func anEditWhoseCodeCouldntBeSent_thenTheOldEmailTypedBack_isSentAgain() async {
        let harness = await editing()
        let script = harness.client.scripted
        script.identifyResults = [emailMenu, emailMenu]
        script.challengeEmailResults = [Fixtures.network, emailCodeSent]

        await harness.sut.send(.submitForm([otherEmail, phone]))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        await harness.sut.send(.retry)
        #expect(harness.sut.leftStep == nil, "the server answered the identify: the old code is gone")

        await harness.sut.send(.submitForm([email, phone]))

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == email)
        #expect(count(harness, of: emailIdentify) == 2)
    }

    /// The server never heard the edit, so the code the user holds is still good: this is the case kept.
    @Test func anEditThatNeverReachedTheServer_keepsTheCodeTheUserHolds() async {
        let harness = await editing()
        let held = harness.sut.leftStep
        harness.client.scripted.identifyResults.insert(Fixtures.network, at: 0)

        await harness.sut.send(.submitForm([otherEmail, phone]))

        #expect(harness.sut.leftStep == held)
        #expect(harness.sut.leftStep != nil)
        #expect(harness.sut.sent.map(\.kind) == [.email])
    }

    // MARK: What a finished sign-up leaves behind

    private func expectWiped(_ harness: SignupHarness) {
        #expect(harness.sut.entered == nil)
        #expect(harness.sut.typed.isEmpty)
        #expect(harness.sut.held.isEmpty)
        #expect(harness.sut.sent.isEmpty)
        #expect(harness.sut.verified.isEmpty)
        #expect(harness.sut.leftStep == nil)
        #expect(!harness.sut.planPending)
        #expect(!harness.sut.canBypassFailure)
    }

    @Test func anAccountCreated_wipesWhatWasTyped() async {
        let harness = SignupHarness(pair: .bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        #expect(!harness.sut.typed.isEmpty)
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))

        #expect(harness.sut.step == .authenticated)
        expectWiped(harness)
        #expect(harness.sut.lastMenu == nil)
    }

    @Test func aSignupThatEnds_wipesWhatWasTyped() async {
        let harness = SignupHarness(pair: .bothRequired)
        harness.client.scripted.verifyOtpResults[1] = .failure(
            Fixtures.terminal("access_denied", description: "too_many_wrong_otp_attempts"))
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        guard case .failed(_, canRetry: false) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        expectWiped(harness)
    }

    @Test func leavingTheFlow_wipesWhatWasTyped() async {
        let harness = await editing()
        #expect(!harness.sut.typed.isEmpty)

        #expect(harness.sut.goBack() == .exitFlow)

        expectWiped(harness)
    }

    @Test func aFailureThatCanBeRetried_keepsWhatWasTyped() async {
        let harness = SignupHarness(pair: .bothRequired)
        harness.client.scripted.identifyResults.insert(Fixtures.network, at: 0)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))

        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.typed == [email, phone])
    }

    // MARK: Start over

    @Test func startingOver_resetsEverythingTheFailureHeld() async {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        harness.client.scripted.identifyResults[1] = Fixtures.network
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.sut.canBypassFailure)
        #expect(harness.sut.entered == phone)
        #expect(harness.sut.planPending)
        #expect(harness.sut.held == [phone])
        #expect(harness.sut.typed == [email, phone])
        #expect(harness.sut.sent == [email])
        let script = harness.client.scripted
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: true, phone: false)])]
        script.signupResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone])]

        await harness.sut.send(.restart)

        expectWiped(harness)
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(form.fields.map(\.value) == ["", ""])
        #expect(form.fields.map(\.isLocked) == [false, false])
    }

    @Test func startingOver_dropsTheScreenAnEditLeft() async {
        let harness = await editing()
        #expect(harness.sut.leftStep != nil)
        let script = harness.client.scripted
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: true, phone: true)])]
        script.signupResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone])]

        await harness.sut.send(.restart)

        expectWiped(harness)
    }
}
