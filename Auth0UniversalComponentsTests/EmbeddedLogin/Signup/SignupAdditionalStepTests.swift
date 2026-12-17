import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// What sign-up does when the tenant answers the account's creation with more to do (a second factor to set up): it
/// hands over to whatever runs it, comes back with the credentials, and ends cleanly when that is cancelled. Written
/// against the sign-up's own contract only: nothing here knows what runs the step.
@MainActor
@Suite struct SignupAdditionalStepTests {

    private typealias Fixtures = SignupHarness.Fixtures

    private static let enrollMenu: [String: Any] = ["action": "action:enroll:phone:v1", "delivery_methods": ["text"]]
    private let provider = ScriptedAdditionalStepProvider()

    /// A sign-up whose confirmation the tenant answers with a phone to set up.
    private func harness(handingOver: Bool = true) -> SignupHarness {
        let harness = SignupHarness(additionalStep: handingOver ? provider : nil)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([Self.enrollMenu]))]
        return harness
    }

    private func toTheHandOver(_ harness: SignupHarness) async {
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
    }

    // MARK: Handing over

    @Test func aConfirmationThatAsksForMore_isHandedOver_withWhatTheServerAsked() async {
        let harness = harness()

        await toTheHandOver(harness)

        #expect(harness.sut.step == .additionalStep)
        #expect(provider.contexts.map(\.nextActions) == [[.enrollPhone(deliveryMethods: [.text])]])
        #expect(provider.last.log == ["start"])
        #expect(harness.delivered.credentials.isEmpty, "the user isn't signed in yet")
    }

    @Test func theCredentialsTheStepDelivers_reachTheApp_andTheAppIsToldAnAccountWasCreated() async throws {
        let harness = harness()
        await toTheHandOver(harness)
        let context = try #require(provider.contexts.first)

        try context.credentialsDelivery.deliver(credentials: Credentials())

        #expect(harness.delivered.credentials.count == 1)
        #expect(harness.delivered.credentialsAtAccountCreated == [1], "told once, after the app took them")
    }

    @Test func whenTheStepCompletes_theSignupIsDone() async {
        let harness = harness()
        await toTheHandOver(harness)

        provider.last.finish(.completed)

        #expect(harness.sut.step == .authenticated)
    }

    private static let notSignedIn = SignupStep.failed(message: SignupFlowCoordinator.accountCreatedNotSignedIn,
                                                       canRetry: false)

    @Test func whenTheStepIsCancelled_theScreenSaysTheAccountExists() async {
        let harness = harness()
        await toTheHandOver(harness)

        provider.last.finish(.cancelled)

        #expect(harness.sut.step == Self.notSignedIn)
    }

    @Test func whenNothingCanRunTheStep_theScreenSaysTheAccountExists() async {
        let harness = harness()
        await toTheHandOver(harness)

        provider.last.finish(.unavailable(reported: false))

        #expect(harness.sut.step == Self.notSignedIn)
    }

    @Test func whenNothingCanRunTheStep_andTheAppWasTold_noScreenIsAdded() async {
        let harness = harness()
        await toTheHandOver(harness)

        provider.last.finish(.unavailable(reported: true))

        #expect(harness.sut.step == .additionalStep, "the app routes the user itself, as it does from the login")
    }

    @Test func aStepThatFailed_keepsItsOwnErrorScreen() async {
        let harness = harness()
        await toTheHandOver(harness)

        provider.last.finish(.failed)

        #expect(harness.sut.step == .additionalStep, "the step shows its own error and way out")
    }

    @Test func theStepsStartOver_opensTheSignupAgain() async {
        let harness = harness()
        harness.client.scripted.authorizeResults.append(Fixtures.needs([Fixtures.signup()]))
        harness.client.scripted.signupResults.append(Fixtures.needs([Fixtures.identifyEmail]))
        await toTheHandOver(harness)

        provider.last.requestRestart()
        await eventually { harness.sut.step != .additionalStep }
        await settle()

        #expect(harness.sut.step == .collectIdentifier(.email))
        #expect(provider.last.log.contains("cancelAndWait"), "the old step is ended before a new sign-up opens")
    }

    // MARK: A step that ends inside start()

    @Test(arguments: [AdditionalStepResult.cancelled, .unavailable(reported: false)])
    func aStepThatEndsWhileStarting_leavesTheFailureScreen_notTheStepsView(_ result: AdditionalStepResult) async {
        provider.finishOnStart = result
        let harness = harness()

        await toTheHandOver(harness)

        #expect(harness.sut.step == Self.notSignedIn, "the caller doesn't overwrite what the step reported")
        #expect(provider.last.log == ["start"])
    }

    @Test func aStepThatFailsWhileStarting_keepsItsOwnScreen() async {
        provider.finishOnStart = .failed
        let harness = harness()

        await toTheHandOver(harness)

        #expect(harness.sut.step == .additionalStep)
    }

    @Test func aStepThatCompletesWhileStarting_signsTheUserIn() async {
        provider.finishOnStart = .completed
        let harness = harness()

        await toTheHandOver(harness)

        #expect(harness.sut.step == .authenticated)
    }

    @Test func aStepTheAppTookOverWhileStarting_addsNoScreen() async {
        provider.finishOnStart = .unavailable(reported: true)
        let harness = harness()

        await toTheHandOver(harness)

        #expect(harness.sut.step == .additionalStep)
    }

    // MARK: Back

    @Test func back_cancelsTheStep_andTheStepEndsTheSignup() async {
        let harness = harness()
        await toTheHandOver(harness)

        let outcome = harness.sut.goBack()

        #expect(outcome == .ignored, "the sign-up moves when the step reports the cancel")
        #expect(provider.last.log == ["start", "cancel"])
        #expect(harness.sut.step == Self.notSignedIn)
    }

    @Test func back_whileTheStepStoresAnApprovedSignIn_isIgnored() async {
        let harness = harness()
        await toTheHandOver(harness)
        provider.last.ignoresCancel = true

        #expect(harness.sut.goBack() == .ignored)
        #expect(harness.sut.step == .additionalStep)
    }

    @Test func back_afterTheStepIsOver_leavesTheFlow() async {
        let harness = harness()
        await toTheHandOver(harness)
        provider.last.finish(.failed)

        #expect(harness.sut.goBack() == .exitFlow)
    }

    // MARK: Without a provider

    @Test func withNothingToRunIt_aConfirmationThatAsksForMore_endsTheSignupAsBefore() async {
        let harness = harness(handingOver: false)

        await toTheHandOver(harness)

        #expect(harness.sut.step == .failed(message: SignupFailure.ended.message(for: .email), canRetry: false))
        #expect(provider.contexts.isEmpty)
    }

    @Test func aConfirmationWithNothingToDo_isStillTheEnd_evenWithAProvider() async {
        let harness = SignupHarness(additionalStep: provider)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([]))]

        await toTheHandOver(harness)

        #expect(harness.sut.step == .failed(message: SignupFailure.ended.message(for: .email), canRetry: false))
        #expect(provider.contexts.isEmpty)
    }

    // MARK: Capabilities

    @Test func theCapabilitiesTheStepNeeds_areAdvertisedOnceAlongsideSignups() {
        let all = Auth0SignupInteractor.capabilities(adding: [.enrollPhone, .verifyOTP, .signup])

        #expect(all.contains(.enrollPhone))
        #expect(all.filter { $0 == .signup }.count == 1)
        #expect(all.filter { $0 == .verifyOTP }.count == 1)
        #expect(Auth0SignupInteractor.capabilities(adding: []) == Auth0SignupInteractor.capabilities)
    }
}
