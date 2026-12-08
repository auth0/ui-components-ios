import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// "Email verified" on the screen that follows the first verified code, when another identifier's screen follows.
/// Never when the code leads straight to the account. The password screen is in `SignupVerifiedNoticePasswordTests`.
@MainActor
@Suite struct SignupVerifiedNoticeTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    private func opened(_ harness: SignupHarness) async -> SignupHarness {
        await harness.sut.send(.start)
        return harness
    }

    // MARK: Another identifier follows

    @Test(arguments: [SignupHarness.Pair.bothRequired, .emailRequiredPhoneOptional])
    func theEmailsCode_leadingToTheHeldPhone_saysTheEmailIsVerified(pair: SignupHarness.Pair) async {
        let harness = await opened(SignupHarness(pair: pair))
        await harness.sut.send(.submitForm([email, phone]))
        #expect(harness.sut.verifiedNotice == nil, "nothing is verified yet")

        await harness.sut.send(.submitCode("111111"))

        guard case .chooseDelivery = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.verifiedNotice?.kind == .email)
    }

    @Test func theNotice_isNotRepeated_byTheNextRequestOnThePhone() async {
        let harness = await opened(SignupHarness(pair: .bothRequired))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        let notice = harness.sut.verifiedNotice

        await harness.sut.send(.chooseDelivery(.text))

        #expect(harness.sut.verifiedNotice == notice, "choosing a text is no new verification")
    }

    @Test func aPhoneThatOnlyTakesTexts_hasItsCodeScreenSayTheEmailIsVerified() async {
        let harness = await opened(SignupHarness.withTextOnlyPhone(.bothRequired))
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == phone)
        #expect(harness.sut.verifiedNotice?.kind == .email)
    }

    @Test func aRequiredPhoneFirst_saysThePhoneIsVerified_onTheEmailsCodeScreen() async {
        let harness = await opened(SignupHarness(pair: .emailOptionalPhoneRequired))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("111111"))

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == email)
        #expect(harness.sut.verifiedNotice?.kind == .phone)
    }

    /// The code was accepted before the connection was lost: the screen "Try again" leads to says so.
    @Test func tryAgain_afterTheHeldPhonesCodeWasLost_saysTheEmailIsVerified() async {
        let harness = SignupHarness.withTextOnlyPhone(.bothRequired)
        let script = harness.client.scripted
        script.challengePhoneResults.insert(Fixtures.network, at: 0)
        script.identifyResults.append(script.identifyResults[1])
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.verifiedNotice == nil, "a failure screen says nothing was verified")

        await harness.sut.send(.retry)

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == phone)
        #expect(harness.sut.verifiedNotice?.kind == .email)
    }

    // MARK: Nothing follows but the account, or the form

    @Test func theLastCode_createsTheAccount_withoutANotice() async {
        let harness = await opened(SignupHarness(pair: .bothRequired))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil)
    }

    @Test func anOptionalPhoneLeftEmpty_createsTheAccount_withoutANotice() async {
        let harness = await opened(SignupHarness(pair: .emailRequiredPhoneOptional))
        await harness.sut.send(.submitForm([email, SignupIdentifierValue(kind: .phone, value: "")]))

        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil)
    }

    @Test(arguments: [SignupIdentifierKind.email, .phone])
    func aSingleIdentifier_whoseCodeCreatesTheAccount_hasNoNotice(kind: SignupIdentifierKind) async {
        let harness = SignupHarness(kind: kind)
        await harness.onTheCodeScreen(kind == .email ? email : phone)
        if case .chooseDelivery = harness.sut.step { await harness.sut.send(.chooseDelivery(.text)) }

        await harness.sut.send(.submitCode("123456"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.verifiedNotice == nil)
    }

    /// The form comes back to fix the number: its read-only email already says it is verified.
    @Test func aHeldPhoneTheServerRejects_returnsToTheForm_withoutANotice() async {
        let harness = await opened(SignupHarness(pair: .emailRequiredPhoneOptional))
        harness.client.scripted.identifyResults[1] = Fixtures.needs([Fixtures.identifyPhone, Fixtures.confirmSignup],
                                                                    subReason: "invalid_phone")
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        guard case .collectForm = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.verifiedNotice == nil)
    }

    @Test func eachNotice_isANewOne() {
        #expect(SignupVerifiedNotice(kind: .email) != SignupVerifiedNotice(kind: .email))
    }
}
