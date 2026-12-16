@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

@Suite
@MainActor
struct EmbeddedPhoneEnrollmentBindingTests {

    private typealias Fix = EmbeddedAuthFixtures

    private static let enrollMenu: [String: Any] = ["action": "action:enroll:phone:v1",
                                                    "delivery_methods": ["text", "voice"]]
    private static let recovery: [String: Any] = ["action": "action:enroll:recovery-code:v1"]

    private let client = StubEmbeddedAuthClient()
    private let delivery = StubCredentialsDelivery()
    private let delegate = RecordingDelegate()

    @MainActor
    private final class RecordingDelegate: AdditionalStepDelegate {
        private(set) var results: [AdditionalStepResult] = []
        func additionalStepDidFinish(_ result: AdditionalStepResult) { results.append(result) }
        func additionalStepRequestedRestart() {}
    }

    private func controller(_ actions: [NextAction]) -> MfaController? {
        let step = EmbeddedMfaStep(bindings: [EmbeddedPhoneEnrollmentBinding(policy: PhoneEnrollmentPolicy(
            resendCooldownSeconds: 0))])
        let context = AdditionalStepContext(nextActions: actions, client: client, credentialsDelivery: delivery)
        let controller = (step.makeSession(context: context, delegate: delegate) as? EmbeddedMfaSession)?.controller
        controller?.start()
        return controller
    }

    private func list(_ controller: MfaController?) -> AuthenticatorListModel? {
        if case let .authenticatorList(model)? = controller?.step { return model }
        return nil
    }

    private func number(_ controller: MfaController?) -> PhoneEnrollmentModel? {
        if case let .factor(step)? = controller?.step { return step.model as? PhoneEnrollmentModel }
        return nil
    }

    private func code(_ controller: MfaController?) -> PhoneCodeChallengeModel? {
        if case let .factor(step)? = controller?.step { return step.model as? PhoneCodeChallengeModel }
        return nil
    }

    private let textMenu: [NextAction] = [.enrollPhone(deliveryMethods: [.text, .voice])]

    // MARK: What it reads and advertises

    @Test func itOffersOneRow_whenTheServerCanText() {
        #expect(EmbeddedPhoneEnrollmentBinding().offers(in: textMenu).map(\.id) == ["phoneEnrollment:0"])
        #expect(EmbeddedPhoneEnrollmentBinding().offers(in: [.enrollPhone(deliveryMethods: [.text])]).count == 1)
    }

    @Test func itOffersNothing_whenTheServerOnlyCalls_orOffersSomethingElse() {
        #expect(EmbeddedPhoneEnrollmentBinding().offers(in: [.enrollPhone(deliveryMethods: [.voice])]).isEmpty)
        #expect(EmbeddedPhoneEnrollmentBinding().offers(in: [.enrollTotp, .enrollRecoveryCode]).isEmpty)
    }

    @Test func itAdvertisesWhatSettingUpAPhoneNeeds_andNothingMore() {
        #expect(EmbeddedPhoneEnrollmentBinding().capabilities == [.enrollPhone, .verifyOTP])
        let step = EmbeddedMfaStep(bindings: [EmbeddedPhoneEnrollmentBinding()])
        #expect(step.capabilities == [.enrollPhone, .verifyOTP])
    }

    @Test func theDefaultStep_doesNotAdvertiseEnrollment_untilTheAppAsks() {
        let all = EmbeddedMfaStep().capabilities

        #expect(!all.contains(.enrollPhone))
        #expect(!all.contains(.enrollRecoveryCode))
    }

    // MARK: End to end, with the sheet

    @Test func theMenuIsAList_thenTheNumber_thenTheCode_thenTheCredentialsGoToTheApp() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifySMS])]
        let sut = controller(textMenu)
        #expect(list(sut)?.header == .enroll)
        #expect(list(sut)?.rows.map(\.title) == ["Phone"])
        #expect(list(sut)?.rows.map(\.actionTitle) == ["Set up"], "a word, not a chevron")
        #expect(client.calls.isEmpty, "nothing is sent before the user chooses")

        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+1 555 123 0000")
        await eventually { code(sut) != nil }
        #expect(client.calls == [.enrollPhone("+15551230000", deliveryMethod: .text)])

        code(sut)?.submit("123456")
        await eventually { delivery.delivered.count == 1 }
        #expect(client.calls.last == .verifyOtp(code: "123456", type: .oob))
        await eventually { delegate.results.count == 1 }
        #expect(delegate.results == [.completed])
    }

    @Test func aNumberTheServerRejects_staysOnTheNumber() async {
        client.enrollPhoneResults = [Fix.needs([Self.enrollMenu], subReason: "invalid_phone")]
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }

        number(sut)?.submit("+15550000000")
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .invalidNumber)
        #expect(delegate.results.isEmpty)
    }

    @Test func tooManyMessages_staysOnTheNumber() async {
        client.enrollPhoneResults = [Fix.needs([Self.enrollMenu], subReason: "too_many_requests")]
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }

        number(sut)?.submit("+15551230000")
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .tooManyRequests)
    }

    @Test func aWrongCode_staysOnTheCode_andTheNextOneSignsIn() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifySMS])]
        client.verifyOtpResults = [.failure(Fix.needs([Fix.verifySMS], subReason: "invalid_code")),
                                   .success(Credentials())]
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        code(sut)?.submit("000000")
        await eventually { code(sut)?.isCodeRejected == true }
        #expect(delivery.delivered.isEmpty)

        code(sut)?.submit("123456")
        await eventually { delivery.delivered.count == 1 }
    }

    @Test func resend_asksTheServerToTextTheSameNumberAgain() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifySMS]), Fix.needs([Fix.verifySMS])]
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        code(sut)?.resend()
        await eventually { client.calls.count == 2 }

        #expect(client.calls == [.enrollPhone("+15551230000", deliveryMethod: .text),
                                 .enrollPhone("+15551230000", deliveryMethod: .text)])
    }

    @Test func closingTheSheet_goesBackToTheList() async {
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }

        number(sut)?.switchFactor()

        #expect(list(sut) != nil)
        #expect(delegate.results.isEmpty)
    }

    @Test func aSessionTheServerEnded_isTheEnginesErrorScreen() async {
        client.enrollPhoneResults = [Fix.noActiveSession]
        let sut = controller(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }

        number(sut)?.submit("+15551230000")
        await eventually { if case .error = sut?.step { true } else { false } }

        guard case let .error(model)? = sut?.step else { Issue.record("expected the error screen"); return }
        #expect(model.error == .tokenInvalid)
    }
}
