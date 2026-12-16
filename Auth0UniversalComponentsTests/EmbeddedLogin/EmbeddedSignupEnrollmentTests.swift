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

        #expect(step.capabilities == [.enrollPhone, .verifyOTP, .enrollRecoveryCode, .confirmRecoveryCode])
    }

    @Test func theSignIns_ownStep_neverSetsAnythingUp() {
        let step = EmbeddedMfaStep(configuration: MfaConfiguration())

        #expect(!step.capabilities.contains(.enrollPhone))
        #expect(!step.capabilities.contains(.enrollRecoveryCode))
    }

    @Test func aSignupInteractor_advertisesWhatItsStepCanRun() {
        let withStep = Auth0SignupInteractor.capabilities(adding: EmbeddedMfaStep(
            bindings: EmbeddedMfaStep.enrollmentBindings).capabilities)
        let withoutStep = Auth0SignupInteractor.capabilities(adding: [])

        #expect(withStep.contains(.enrollPhone))
        #expect(!withoutStep.contains(.enrollPhone))
    }

    @Test func theViews_needNoSettingToSetAFactorUp() {
        _ = EmbeddedSignupView { _ in }
        _ = EmbeddedSignupView(mfa: MfaConfiguration()) { _ in }
        _ = EmbeddedLoginView { _ in }
    }
}
