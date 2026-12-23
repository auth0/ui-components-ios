@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// Setting a factor up at the end of sign-up is the server's decision: the sign-up always says what it can run, and
/// the server offers it only when the tenant's policy asks for it. The sign-in is never affected.
@MainActor
@Suite
struct EmbeddedSignupEnrollmentTests {

    @Test func aSignupStep_canSetAPhoneUp_andEndWithARecoveryCodeToSave() {
        let step = EmbeddedMfaStep(bindings: EmbeddedMfaStep.enrollmentBindings)

        #expect(step.capabilities == [.enrollPhone, .verifyOTP, .enrollTotp, .confirmTotp, .enrollRecoveryCode,
                                      .confirmRecoveryCode])
    }

    @Test func theSignIns_ownStep_neverSetsAnythingUp() {
        let step = EmbeddedMfaStep(configuration: MfaConfiguration())

        #expect(!step.capabilities.contains(.enrollPhone))
        #expect(!step.capabilities.contains(.enrollTotp))
        #expect(!step.capabilities.contains(.enrollRecoveryCode))
    }

    @Test func aSignupInteractor_advertisesWhatItsStepCanRun() {
        let withStep = Auth0SignupInteractor.capabilities(adding: EmbeddedMfaStep(
            bindings: EmbeddedMfaStep.enrollmentBindings).capabilities)
        let withoutStep = Auth0SignupInteractor.capabilities(adding: [])

        #expect(withStep.contains(.enrollPhone))
        #expect(!withoutStep.contains(.enrollPhone))
    }

    // MARK: Over the sign-up, with the real step

    private typealias Fixtures = SignupHarness.Fixtures

    /// The sign-up against `SessionAwareEmbeddedAuthClient` (the session is opened by `authorize` first, as on a
    /// device), handing over to the real enrollment step. The confirmation is answered with `menu`.
    private func signup(answering menu: [[String: Any]], onError: ((MfaError) -> MfaErrorHandling)? = nil)
        -> (SignupHarness, EmbeddedMfaStep) {
        let step = EmbeddedMfaStep(bindings: EmbeddedMfaStep.enrollmentBindings)
        step.errorHandler = onError
        let harness = SignupHarness(additionalStep: step)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs(menu))]
        return (harness, step)
    }

    private func toTheHandOver(_ harness: SignupHarness) async {
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
    }

    @Test func aConfirmationAnsweredWithAPhoneToSetUp_landsOnTheEnrollmentList_withTheSignUpNotFinished() async {
        let (harness, _) = signup(answering: [["action": "action:enroll:phone:v1", "delivery_methods": ["text"]]])

        await toTheHandOver(harness)

        #expect(harness.sut.step == .additionalStep)
        guard let session = harness.sut.additionalStep as? EmbeddedMfaSession,
              case let .authenticatorList(list) = session.controller.step else {
            Issue.record("expected the enrollment list, got \(String(describing: harness.sut.additionalStep))")
            return
        }
        #expect(list.header == .enroll)
        #expect(list.rows.map(\.factor) == [.phoneEnrollment])
        #expect(harness.delivered.credentials.isEmpty, "not signed in until the last step")
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    @Test func aConfirmationAnsweredWithAnAuthenticatorApp_landsOnTheEnrollmentList_withTheSignUpNotFinished() async {
        let (harness, _) = signup(answering: [["action": "action:enroll:totp:v1"]])

        await toTheHandOver(harness)

        #expect(harness.sut.step == .additionalStep)
        guard let session = harness.sut.additionalStep as? EmbeddedMfaSession,
              case let .authenticatorList(list) = session.controller.step else {
            Issue.record("expected the enrollment list, got \(String(describing: harness.sut.additionalStep))")
            return
        }
        #expect(list.header == .enroll)
        #expect(list.rows.map(\.factor) == [.totpEnrollment])
        #expect(harness.delivered.credentials.isEmpty, "not signed in until the last step")
    }

    @Test func aPhoneAndAnAuthenticatorApp_areBothListed_theAuthenticatorFirst() async {
        let (harness, _) = signup(answering: [["action": "action:enroll:phone:v1", "delivery_methods": ["text"]],
                                              ["action": "action:enroll:totp:v1"]])

        await toTheHandOver(harness)

        guard let session = harness.sut.additionalStep as? EmbeddedMfaSession,
              case let .authenticatorList(list) = session.controller.step else {
            Issue.record("expected the enrollment list, got \(String(describing: harness.sut.additionalStep))")
            return
        }
        #expect(list.rows.map(\.factor) == [.totpEnrollment, .phoneEnrollment])
    }

    @Test func aMenuNoEnrollmentCanRun_endsOnAFailureScreen_andTheAppIsToldNoFactorWasAvailable() async {
        var told: [MfaError] = []
        let (harness, _) = signup(answering: [["action": "action:enroll:push:v1"]],
                                  onError: { told.append($0); return .notHandled })

        await toTheHandOver(harness)

        #expect(harness.sut.step == .failed(message: SignupFlowCoordinator.accountCreatedNotSignedIn, canRetry: false),
                "not the step's view over a finished controller, and not a spinner")
        #expect(told == [.noEligibleFactors])
        #expect(harness.delivered.credentials.isEmpty)
    }

    @Test func aMenuNoEnrollmentCanRun_whenTheAppRoutesTheUserItself_addsNoScreen() async {
        var told: [MfaError] = []
        let (harness, _) = signup(answering: [["action": "action:enroll:push:v1"]],
                                  onError: { told.append($0); return .handled })

        await toTheHandOver(harness)

        #expect(told == [.noEligibleFactors])
        #expect(harness.sut.step == .additionalStep, "the app took over, as it does from the login")
    }
}
