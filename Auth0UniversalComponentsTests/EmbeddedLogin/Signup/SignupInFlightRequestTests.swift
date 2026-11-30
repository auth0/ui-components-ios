import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// What the sign-up shows while a request is on its way, and what a request does when its screen goes away first.
@MainActor
@Suite struct SignupInFlightRequestTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    /// Email required, phone optional; the phone can't be identified, so the failure offers to go on without it.
    private func failedOnTheOptionalPhone() async -> SignupHarness {
        let harness = SignupHarness(pair: .emailRequiredPhoneOptional)
        harness.client.scripted.identifyResults[1] = Fixtures.network
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        return harness
    }

    // MARK: The bypass keeps its button while it runs

    @Test func theBypass_staysOnScreenWhileItsRequestRuns_andGoesWhenItEnds() async {
        let harness = await failedOnTheOptionalPhone()
        #expect(harness.sut.bypassKind != nil)
        harness.gate.holds = [.confirm]

        let request = Task { await harness.sut.send(.skip) }
        await harness.gate.untilHolding()

        #expect(harness.sut.isSubmitting)
        #expect(harness.sut.bypassKind != nil, "its button, with the spinner, is on screen until the request ends")
        guard case .failed = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        harness.gate.release()
        await request.value

        #expect(harness.sut.step == .authenticated)
        #expect(harness.sut.bypassKind == nil)
        #expect(!harness.sut.isSubmitting)
    }

    @Test func theBypass_thatFails_isNotOfferedAgain() async {
        let harness = await failedOnTheOptionalPhone()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network)]

        await harness.sut.send(.skip)

        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.bypassKind == nil, "the account is what failed, and Try again creates it")
    }

    @Test func aRequestOtherThanTheBypass_clearsItAtOnce() async {
        let harness = await failedOnTheOptionalPhone()
        harness.client.scripted.identifyResults.append(
            Fixtures.needs([Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone),
                            Fixtures.identifyPhone, Fixtures.confirmSignup]))

        await harness.sut.send(.retry)

        #expect(harness.sut.bypassKind == nil)
    }

    // MARK: A screen that goes away

    @Test func aCancelledRequest_createsNoAccount_andLeavesTheScreenUsable() async {
        let harness = SignupHarness()
        await harness.sut.send(.start)
        await harness.sut.send(.submitIdentifier(email))
        let codeScreen = harness.sut.step
        harness.gate.holds = [.verify]

        let request = Task { await harness.sut.send(.submitCode("123456")) }
        await harness.gate.untilHolding()
        request.cancel()
        harness.gate.release()
        await request.value

        #expect(!harness.client.calls.contains(.confirmSignup), "no account for a screen that is gone")
        #expect(harness.delivered.credentials.isEmpty)
        #expect(!harness.sut.isSubmitting, "a cancelled request doesn't leave the sign-up locked")
        #expect(harness.sut.step == codeScreen)
    }

    @Test func aRequestCancelledWhileTheAccountIsCreated_doesNotCallTheApp() async {
        let harness = SignupHarness()
        await harness.sut.send(.start)
        await harness.sut.send(.submitIdentifier(email))
        harness.gate.holds = [.confirm]

        let request = Task { await harness.sut.send(.submitCode("123456")) }
        await harness.gate.untilHolding()
        request.cancel()
        harness.gate.release()
        await request.value

        #expect(harness.delivered.credentials.isEmpty, "onAuthenticated isn't called after the screen went away")
        #expect(!harness.sut.isSubmitting)
    }
}
