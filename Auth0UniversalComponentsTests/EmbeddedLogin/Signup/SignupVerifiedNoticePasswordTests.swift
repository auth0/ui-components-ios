import Auth0
import Testing
@testable import Auth0UniversalComponents

/// "Email verified" (or "Phone number verified") for each identifier on whichever screen follows its code: the other
/// identifier's or the password's. Never when the code creates the account at once: "Account created" comes first.
@MainActor
@Suite struct SignupVerifiedNoticePasswordTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    // MARK: One identifier

    @Test(arguments: [SignupIdentifierKind.email, .phone])
    func theOnlyIdentifier_isSaidVerified_onThePasswordScreen(kind: SignupIdentifierKind) async throws {
        let harness = await SignupHarness.onThePasswordScreen(kind: kind)

        #expect(harness.passwordStep != nil)
        #expect(try #require(harness.sut.verifiedNotice).kind == kind)
    }

    @Test func noPasswordToCollect_createsTheAccount_withoutANotice() async {
        let harness = SignupHarness()
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil, "Account created comes first")
    }

    @Test func creatingTheAccount_addsNoNotice() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        #expect(harness.sut.verifiedNotice != nil)

        await harness.sut.send(.submitPassword(SignupHarness.goodPassword))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil, "the app says Account created; the sign-up says nothing more")
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func backAndContinue_toThePasswordScreen_saysNothingAgain() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        let notice = try #require(harness.sut.verifiedNotice)

        harness.sut.goBack()
        await harness.sut.send(.submitIdentifier(email))

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.verifiedNotice?.id == notice.id, "the same notice, not a new one")
    }

    // MARK: Two identifiers

    @Test func bothRequired_sayEachIsVerified_thenTheAppSaysAccountCreated() async throws {
        let harness = SignupHarness.withPassword(.bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        let first = try #require(harness.sut.verifiedNotice)
        #expect(first.kind == .email, "on the phone's screen")

        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))

        let second = try #require(harness.sut.verifiedNotice)
        #expect(harness.passwordStep != nil)
        #expect(second.kind == .phone, "on the password screen")
        #expect(second.id != first.id)

        await harness.sut.send(.submitPassword(SignupHarness.goodPassword))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func anOptionalPhoneEntered_saysEachIsVerified_andSkippingThePassword_createsTheAccount() async throws {
        let harness = SignupHarness.withPassword(.emailRequiredPhoneOptional, required: false)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.sut.verifiedNotice?.kind == .email)
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))
        #expect(harness.sut.verifiedNotice?.kind == .phone)

        await harness.sut.send(.continueWithoutPassword)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func bothRequired_withoutAPassword_sayTheEmailIsVerified_andTheLastCodeSaysNothing() async throws {
        let harness = SignupHarness(pair: .bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.sut.verifiedNotice?.kind == .email)
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil, "Account created comes first; the phone's code says nothing")
    }

    @Test func anOptionalPhoneLeftEmpty_saysTheEmailIsVerified_onThePasswordScreen() async throws {
        let harness = SignupHarness.withPassword(.emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email]))
        await harness.sut.send(.submitCode("111111"))

        #expect(harness.passwordStep != nil)
        #expect(try #require(harness.sut.verifiedNotice).kind == .email)
    }

    @Test func aRequiredPhoneFirst_saysThePhoneIsVerified() async throws {
        let harness = SignupHarness.withPassword(.emailOptionalPhoneRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([phone]))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("111111"))

        #expect(harness.passwordStep != nil)
        #expect(try #require(harness.sut.verifiedNotice).kind == .phone)
    }
}

/// The one rule for what a screen says about the code that led to it.
@Suite struct SignupVerifiedNoticeRuleTests {

    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let challenge = SignupChallenge(index: 0, deliveries: [.text, .voice])
    private let password = SignupPasswordStep(rules: SignupPasswordRules(isRequired: true),
                                              account: SignupHarness.email)

    @Test func anotherScreenToActOn_saysTheCodeWasAccepted() {
        let leadsTo: [SignupStep] = [
            .collectIdentifier(.phone),
            .chooseDelivery(SignupDeliveryStep(identifier: phone, challenge: challenge)),
            .collectCode(SignupCodeStep(identifier: phone, challenge: challenge, delivery: .text)),
            .collectPassword(password)
        ]
        for next in leadsTo {
            #expect(SignupVerifiedNotice.after(verifying: .email, leadingTo: next)?.kind == .email, "\(next)")
        }
        #expect(SignupVerifiedNotice.after(verifying: .phone, leadingTo: .collectPassword(password))?.kind == .phone)
    }

    @Test func theAccount_aFailure_theForm_orTheSameIdentifierAgain_sayNothing() {
        let leadsTo: [SignupStep] = [
            .authenticated, .failed(message: "x", canRetry: true), .failed(message: "x", canRetry: false),
            .unavailable, .loading, .collectForm(SignupFormStep(fields: [])),
            .collectIdentifier(.phone),
            .collectCode(SignupCodeStep(identifier: phone, challenge: challenge, delivery: .text))
        ]
        for next in leadsTo {
            #expect(SignupVerifiedNotice.after(verifying: .phone, leadingTo: next) == nil, "\(next)")
        }
    }

    @Test func eachNotice_isANewOne() {
        let next = SignupStep.collectPassword(password)
        #expect(SignupVerifiedNotice.after(verifying: .email, leadingTo: next)?.id
                != SignupVerifiedNotice.after(verifying: .email, leadingTo: next)?.id)
    }
}
