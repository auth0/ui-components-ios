import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// What names a screen, so the host replaces one screen with another instead of updating it in place, and what
/// VoiceOver reads after the heading. The host animates, focuses and announces on a change of identity: a code step
/// that follows a code step, and a failure that follows a failure, must change it.
@MainActor
@Suite struct SignupScreenIdentityTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    // MARK: Two code screens in a row

    @Test func theEmailsCode_andThePhonesCodeThatFollowsIt_areDifferentScreens() async {
        let harness = SignupHarness.withTextOnlyPhone(.bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        let emailCode = harness.sut.step

        await harness.sut.send(.submitCode("111111"))
        let phoneCode = harness.sut.step

        guard case let .collectCode(first) = emailCode, case let .collectCode(second) = phoneCode else {
            Issue.record("\(emailCode), \(phoneCode)")
            return
        }
        #expect(first.identifier == email)
        #expect(second.identifier == phone)
        #expect(emailCode.identity != phoneCode.identity,
                "one screen updated in place would keep the email's digits, cooldown and focus for the phone's code")
    }

    @Test func aCodeScreen_updatedForTheSameIdentifier_staysTheSameScreen() async {
        let harness = SignupHarness.withTextOnlyPhone(.bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        let before = harness.sut.step
        harness.client.scripted.challengeEmailResults.append(
            Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail, Fixtures.identifyEmail,
                            Fixtures.identifyPhone]))

        await harness.sut.send(.resend)

        #expect(harness.sut.step.identity == before.identity)
    }

    @Test(arguments: SignupIdentifierKind.allCases)
    func eachCodeScreen_namesWhatItVerifies(kind: SignupIdentifierKind) {
        #expect(kind.codeTitle.localizedCaseInsensitiveContains(kind == .email ? "email" : "phone"))
        #expect(kind.codeFieldLabel.localizedCaseInsensitiveContains(kind == .email ? "email" : "phone"))
        #expect(SignupIdentifierKind.allCases.filter { $0.codeTitle == kind.codeTitle } == [kind])
    }

    // MARK: A failure after a failure

    @Test func aFailureThatSaysWhatTheLastOneSaid_isANewScreen() async {
        let harness = SignupHarness()
        harness.client.scripted.authorizeResults = [Fixtures.network, Fixtures.network]
        await harness.sut.send(.start)
        let first = harness.sut.step
        let firstIdentity = first.screenIdentity(failures: harness.sut.failureCount)

        await harness.sut.send(.retry)
        let second = harness.sut.step

        #expect(first == second, "the same words")
        #expect(second.screenIdentity(failures: harness.sut.failureCount) != firstIdentity)
        #expect(harness.sut.failureCount == 2)
    }

    @Test func aScreenThatIsntAFailure_doesNotChangeWithTheCount() {
        #expect(SignupStep.loading.screenIdentity(failures: 1) == SignupStep.loading.screenIdentity(failures: 7))
    }

    // MARK: What is read after the heading

    @Test func aFailure_readsItsMessage() async {
        let harness = SignupHarness()
        harness.client.scripted.authorizeResults = [Fixtures.network]
        await harness.sut.send(.start)

        guard case let .failed(message, _) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.step.spokenAfterHeading(.default) == message.english)
    }

    @Test func aFormBackWithARejectedNumber_readsTheErrorToo() async {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        harness.client.scripted.identifyResults[1] = Fixtures.needs([Fixtures.identifyPhone, Fixtures.confirmSignup],
                                                                    subReason: "Invalid phone format.")
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step.spokenAfterHeading(.default)
                == "Verified: your email address. \(SignupFailure.invalidPhone.message(for: .phone).english)")
    }

    @Test func anExpiredCodeScreen_alwaysSaysItExpired() async {
        let harness = SignupHarness(pair: .emailOptionalPhoneRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        guard case let .chooseDelivery(choice) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        let code = SignupCodeStep(identifier: choice.identifier, challenge: choice.challenge, delivery: .text).expired()

        #expect(code.message(failure: nil) == SignupFailure.codeExpired.message(for: .phone))
        #expect(code.message(failure: .invalidCode) == SignupFailure.invalidCode.message(for: .phone))
        #expect(SignupCodeStep(identifier: choice.identifier, challenge: choice.challenge, delivery: .text)
                    .message(failure: nil) == nil)
    }

    @Test func theFormAfterAnEdit_says_whichIdentifierIsVerified() async {
        let harness = SignupHarness(pair: .bothRequired)
        await harness.sut.send(.start)
        #expect(harness.sut.step.spokenAfterHeading(.default) == nil, "nothing is verified on the first form")
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        harness.sut.goBack()

        #expect(harness.sut.step.spokenAfterHeading(.default) == "Verified: your email address.")
    }
}
