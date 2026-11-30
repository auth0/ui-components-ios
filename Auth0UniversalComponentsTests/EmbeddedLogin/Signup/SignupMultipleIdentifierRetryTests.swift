import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// "Try again" in the sign-up with an email and a phone number: after a lost connection, the sign-up goes on from where
/// it was, with what the user typed, and never creates the account or asks again for what it has.
@MainActor
@Suite struct SignupMultipleIdentifierRetryTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let otherEmail = SignupIdentifierValue(kind: .email, value: "sarah@example.com")
    private let otherPhone = SignupIdentifierValue(kind: .phone, value: "+15559876543")
    private let phoneIdentify = StubEmbeddedAuthClient.Call.identify("+15551234567", type: .phone)

    private func count(_ harness: SignupHarness, of call: StubEmbeddedAuthClient.Call) -> Int {
        harness.client.calls.filter { $0 == call }.count
    }

    private func fieldValues(_ harness: SignupHarness) -> [String] {
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return [] }
        return form.fields.map(\.value)
    }

    /// A phone that only takes texts, so no choice is asked and the code goes out at once. The first text is lost.
    private func harness(_ pair: SignupHarness.Pair) async -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        let script = harness.client.scripted
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone, methods: ["text"])
        let confirm = pair == .bothRequired ? [] : [Fixtures.confirmSignup]
        let menu = Fixtures.needs([challenge, Fixtures.identifyPhone] + confirm)
        script.identifyResults = [script.identifyResults[0], menu, menu]
        script.challengePhoneResults = [Fixtures.network,
                                        Fixtures.needs([Fixtures.verifySMS, challenge, Fixtures.identifyPhone]
                                                       + confirm)]
        await harness.sut.send(.start)
        return harness
    }

    // MARK: A code that couldn't be sent

    @Test(arguments: [SignupHarness.Pair.bothRequired, .emailRequiredPhoneOptional])
    func aLostConnectionSendingTheHeldPhonesCode_isRetriedByIdentifyingItAgain(pair: SignupHarness.Pair) async {
        let harness = await harness(pair)
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == phone, "the number is still the one being verified")
        #expect(count(harness, of: phoneIdentify) == 2, "no code was sent, so identifying it again costs nothing")
        #expect(count(harness, of: .confirmSignup) == 0, "an unverified number never creates the account")
        #expect(count(harness, of: .verifyOtp(code: "111111", type: .oob)) == 1)
    }

    // MARK: The form after a lost connection

    @Test func aLostConnectionOnTheForm_comesBackWithWhatWasTyped() async {
        let harness = SignupHarness(pair: .bothRequired)
        harness.client.scripted.identifyResults.insert(Fixtures.network, at: 0)
        await harness.sut.send(.start)

        await harness.sut.send(.submitForm([email, phone]))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        #expect(fieldValues(harness) == [email.value, phone.value])
    }

    @Test func aLostConnectionAfterAnEdit_keepsTheCodeTheUserStillHolds() async {
        let harness = SignupHarness(pair: .bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        let emailCode = harness.sut.step
        harness.sut.goBack()
        harness.client.scripted.identifyResults.insert(Fixtures.network, at: 0)

        await harness.sut.send(.submitForm([otherEmail, phone]))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        await harness.sut.send(.retry)
        #expect(fieldValues(harness) == [otherEmail.value, phone.value])

        await harness.sut.send(.submitForm([email, phone]))

        #expect(harness.sut.step == emailCode, "the first email is unchanged: back to its code")
        #expect(count(harness, of: .identify(email.value, type: .email)) == 1, "it isn't identified again")
    }
}
