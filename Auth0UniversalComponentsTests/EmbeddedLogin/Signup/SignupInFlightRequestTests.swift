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
