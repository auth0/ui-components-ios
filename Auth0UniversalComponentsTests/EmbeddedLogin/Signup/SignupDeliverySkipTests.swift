import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// "Skip for now" on the screen that asks how to get an optional phone's code, with the rule of the code screen: the
/// phone is optional, every required identifier is verified, and the server offers to create the account.
@MainActor
@Suite struct SignupDeliverySkipTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    private func onTheDeliveryScreen(_ pair: SignupHarness.Pair) async -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        if pair != .emailOptionalPhoneRequired { await harness.sut.send(.submitCode("111111")) }
        return harness
    }

    private func identifyCalls(_ harness: SignupHarness) -> [StubEmbeddedAuthClient.Call] {
        harness.client.calls.filter { if case .identify = $0 { return true } else { return false } }
    }

    private func choice(_ harness: SignupHarness) -> SignupDeliveryStep? {
        guard case let .chooseDelivery(choice) = harness.sut.step else {
            Issue.record("\(harness.sut.step)")
            return nil
        }
        return choice
    }

    @Test func anOptionalPhoneOfferingTextAndVoice_canBeSkipped_andTheAccountIsCreated() async {
        let harness = await onTheDeliveryScreen(.emailRequiredPhoneOptional)
        #expect(choice(harness)?.identifier == phone)
        #expect(choice(harness)?.challenge.deliveries == [.text, .voice])
        #expect(choice(harness)?.canSkip == true)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.count == 1)
        #expect(!harness.client.calls.contains { if case .challengePhone = $0 { return true } else { return false } },
                "no code was sent")
        #expect(harness.client.calls.last == .confirmSignup)
    }

    @Test(arguments: [SignupHarness.Pair.bothRequired, .emailOptionalPhoneRequired])
    func aRequiredPhone_neverOffersSkip_andSkipIsIgnored(pair: SignupHarness.Pair) async {
        let harness = await onTheDeliveryScreen(pair)
        let screen = harness.sut.step
        #expect(choice(harness)?.canSkip == false)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == screen)
        #expect(!harness.client.calls.contains(.confirmSignup))
    }

    @Test func editingFromTheDeliveryScreen_andContinuingUnchanged_returnsToIt() async {
        let harness = await onTheDeliveryScreen(.emailRequiredPhoneOptional)
        let delivery = harness.sut.step
        let identifies = identifyCalls(harness)

        #expect(harness.sut.goBack() == .movedBack)
        await harness.sut.send(.submitForm([email, phone]))

        #expect(harness.sut.step == delivery, "the same screen, with Skip for now still on it")
        #expect(identifyCalls(harness) == identifies, "the number isn't sent again")
    }

    @Test func skippingFromTheDeliveryScreen_afterAnEdit_createsTheAccount() async {
        let harness = await onTheDeliveryScreen(.emailRequiredPhoneOptional)
        harness.sut.goBack()
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
    }

    @Test func aDeliveryFailure_onAnOptionalPhone_canBeBypassed() async {
        let harness = await onTheDeliveryScreen(.emailRequiredPhoneOptional)
        harness.client.scripted.challengePhoneResults = [Fixtures.network]

        await harness.sut.send(.chooseDelivery(.text))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.bypassKind != nil)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.client.calls.filter { $0 == .confirmSignup }.count == 1)
    }

    @Test func aDeliveryFailure_isRetriedOnTheDeliveryScreen() async {
        let harness = await onTheDeliveryScreen(.emailRequiredPhoneOptional)
        harness.client.scripted.challengePhoneResults = [Fixtures.network]
        await harness.sut.send(.chooseDelivery(.text))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        #expect(choice(harness)?.identifier == phone)
        #expect(harness.sut.bypassKind == nil)
    }
}
