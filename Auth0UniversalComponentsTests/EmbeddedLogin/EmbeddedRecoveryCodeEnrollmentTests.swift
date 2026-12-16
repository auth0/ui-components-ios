@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

@Suite
@MainActor
struct EmbeddedRecoveryCodeEnrollmentTests {

    private typealias Fix = EmbeddedAuthFixtures

    private let client = StubEmbeddedAuthClient()
    private let delivery = StubCredentialsDelivery()
    private let delegate = RecordingAdditionalStepDelegate()

    private func transport() -> EmbeddedRecoveryCodeTransport {
        EmbeddedRecoveryCodeTransport(client: client, stager: EmbeddedMfaStager(delivery: delivery),
                                      gate: EmbeddedRequestGate(), menu: { _ in [] })
    }

    // MARK: What it reads and advertises

    @Test func itOffersOneRow_whenTheServerAsksForARecoveryCode() {
        let offers = EmbeddedRecoveryCodeEnrollmentBinding().offers(in: [.enrollRecoveryCode])

        #expect(offers.map(\.id) == ["recovery_code_enrollment:0"])
        #expect(offers.map(\.factor) == [.recoveryCodeEnrollment])
    }

    @Test func itOffersNothing_forAnythingElse() {
        #expect(EmbeddedRecoveryCodeEnrollmentBinding().offers(in: [.verifyRecoveryCode, .enrollTotp]).isEmpty)
    }

    @Test func itAdvertisesWhatItNeeds() {
        #expect(EmbeddedRecoveryCodeEnrollmentBinding().capabilities == [.enrollRecoveryCode, .confirmRecoveryCode])
    }

    // MARK: Asking for the code

    @Test func start_returnsTheNewCodeTheServerGives() async throws {
        client.enrollRecoveryCodeResults = [Fix.needs([Fix.confirmRecoveryCode(newCode: "NEW")])]

        #expect(try await transport().start(while: { true }) == "NEW")
        #expect(client.calls == [.enrollRecoveryCode])
    }

    @Test func start_withoutACode_isUnexpected() async {
        client.enrollRecoveryCodeResults = [Fix.needs([Fix.challengePush])]

        await #expect(throws: MfaError.unexpected(nil)) { try await transport().start(while: { true }) }
    }

    @Test func start_thatClosesTheLoop_isUnexpected() async {
        client.enrollRecoveryCodeResults = [nil]

        await #expect(throws: MfaError.unexpected(nil)) { try await transport().start(while: { true }) }
    }

    @Test func start_withoutAConnection_isANetworkError() async {
        client.enrollRecoveryCodeResults = [Fix.network]

        await #expect(throws: MfaError.network) { try await transport().start(while: { true }) }
    }

    @Test func start_afterTheSessionEnded_isTheEnginesTokenError() async {
        client.enrollRecoveryCodeResults = [Fix.noActiveSession]

        await #expect(throws: MfaError.tokenInvalid) { try await transport().start(while: { true }) }
    }

    // MARK: A phone, then the recovery code, then in

    private let textMenu: [NextAction] = [.enrollPhone(deliveryMethods: [.text])]

    private func controller() -> MfaController? {
        let step = EmbeddedMfaStep(bindings: [
            EmbeddedPhoneEnrollmentBinding(policy: PhoneEnrollmentPolicy(resendCooldownSeconds: 0)),
            EmbeddedRecoveryCodeEnrollmentBinding()])
        let context = AdditionalStepContext(nextActions: textMenu, client: client, credentialsDelivery: delivery)
        let controller = (step.makeSession(context: context, delegate: delegate) as? EmbeddedMfaSession)?.controller
        controller?.start()
        return controller
    }

    private static func isFactor(_ controller: MfaController?, showing modelType: any MfaFactorModel.Type) -> Bool {
        if case let .factor(step)? = controller?.step { return type(of: step.model) == modelType }
        return false
    }

    @Test func theTailOfASetUp_isTheRecoveryCode_withoutAnotherList() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifySMS])]
        client.verifyOtpResults = [.failure(Fix.needs([["action": "action:enroll:recovery-code:v1"]]))]
        client.enrollRecoveryCodeResults = [Fix.needs([Fix.confirmRecoveryCode(newCode: "SAVEME")])]
        let sut = controller()
        guard case let .authenticatorList(list)? = sut?.step else { Issue.record("no list"); return }
        list.select("phoneEnrollment:0")
        await eventually { if case .factor = sut?.step { true } else { false } }
        guard case let .factor(numberStep)? = sut?.step, let number = numberStep.model as? PhoneEnrollmentModel else {
            Issue.record("no number step"); return
        }
        number.submit("+15551230000")
        await eventually { Self.isFactor(sut, showing: PhoneCodeChallengeModel.self) }
        guard case let .factor(codeStep)? = sut?.step, let code = codeStep.model as? PhoneCodeChallengeModel else {
            Issue.record("no code step"); return
        }

        code.submit("123456")
        await eventually { Self.isFactor(sut, showing: RecoveryCodeChallengeModel.self) }

        guard case let .factor(saveStep)? = sut?.step, let save = saveStep.model as? RecoveryCodeChallengeModel else {
            Issue.record("expected the recovery code to save, got \(String(describing: sut?.step))"); return
        }
        #expect(save.newCode == "SAVEME")
        #expect(saveStep.behind?.header == .enroll, "a sheet again, over the same list the number and the code had")
        #expect(saveStep.isLocked, "the code is shown once: it can't be swiped away before it is saved")
        #expect(saveStep.isTall, "the code, the note and the box need more room than a number or a code does")
        #expect(delivery.delivered.isEmpty, "not signed in until the code is saved")

        save.confirm()
        await eventually { delivery.delivered.count == 1 }
        #expect(client.calls.last == .confirmRecoveryCode)
        await eventually { delegate.results == [.completed] }
    }
}
