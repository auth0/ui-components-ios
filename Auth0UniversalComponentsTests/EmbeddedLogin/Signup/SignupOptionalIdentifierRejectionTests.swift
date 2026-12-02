import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// An optional phone the server turns down after the required email is verified: the user fixes the number, or leaves
/// the field empty and Continues, and the account is created without it.
@MainActor
@Suite struct SignupOptionalIdentifierRejectionTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let phoneIdentify = SignupHarness.phoneIdentify

    /// Email required, phone optional, with the phone rejected the way `answer` says.
    private func rejectedPhone(_ answer: EmbeddedAuthError) async -> SignupHarness {
        let harness = await SignupHarness.opened(.emailRequiredPhoneOptional)
        harness.client.scripted.identifyResults[1] = answer
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        return harness
    }

    @Test(arguments: ["invalid_phone", "Invalid phone format."])
    func anOptionalPhoneTheServerRejects_comesBackToTheForm_andCanBeLeftOut(words: String) async {
        let harness = await rejectedPhone(Fixtures.needs([Fixtures.identifyPhone, Fixtures.confirmSignup],
                                                         subReason: words))
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(form.fields.map(\.error) == [nil, .invalidPhone])
        #expect(form.fields.map(\.isLocked) == [true, false])

        await harness.sut.send(.submitForm([email]))    // Continue with the optional field left empty

        #expect(harness.sut.step == .authenticated)
        #expect(harness.count { $0 == phoneIdentify } == 1, "the number isn't sent again")
        #expect(harness.count { $0 == .confirmSignup } == 1)
    }

    @Test func aRejectedPhone_canBeFixedAndSentAgain() async {
        let harness = await rejectedPhone(Fixtures.needs([Fixtures.identifyPhone, Fixtures.confirmSignup],
                                                         subReason: "Invalid phone format."))
        harness.client.scripted.identifyResults.append(
            Fixtures.needs([Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone),
                            Fixtures.identifyPhone, Fixtures.confirmSignup]))

        await harness.sut.send(.submitForm([email, SignupIdentifierValue(kind: .phone, value: "+15550001111")]))

        guard case let .chooseDelivery(choice) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(choice.identifier.value == "+15550001111", "the corrected number is the one sent")
    }

    @Test func aPhoneTheServerClosedTheSessionOver_endsTheSignUpInItsOwnWords() async {
        let harness = await rejectedPhone(Fixtures.terminal("invalid_request", description: "Invalid phone format.",
                                                            statusCode: 400))
        guard case let .failed(message, canRetry) = harness.sut.step else {
            Issue.record("\(harness.sut.step)"); return
        }
        #expect(!canRetry)
        #expect(message == SignupFailure.identifierRejected.message(for: .phone))
        #expect(!message.contains("Invalid phone format"), "the server's words aren't shown")
    }
}
