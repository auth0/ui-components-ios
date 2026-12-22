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
    /// Follows the SDK's rule for the sign-in session: only a continuation or a network error keeps it. It needs
    /// `authorize` first, or every call fails with `no_active_session`.
    private let live = SessionAwareEmbeddedAuthClient()
    private let delivery = StubCredentialsDelivery()
    private let delegate = RecordingDelegate()

    @MainActor
    private final class RecordingDelegate: AdditionalStepDelegate {
        private(set) var results: [AdditionalStepResult] = []
        func additionalStepDidFinish(_ result: AdditionalStepResult) { results.append(result) }
        func additionalStepRequestedRestart() {}
    }

    private func controller(_ actions: [NextAction], client: EmbeddedAuthClient? = nil) -> MfaController? {
        let step = EmbeddedMfaStep(bindings: [EmbeddedPhoneEnrollmentBinding(policy: PhoneEnrollmentPolicy(
            resendCooldownSeconds: 0))])
        let context = AdditionalStepContext(nextActions: actions, client: client ?? self.client,
                                            credentialsDelivery: delivery)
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

    /// A controller over the session-aware client, with its sign-in open, as it is when the login hands over.
    private func liveController(_ actions: [NextAction]) async -> MfaController? {
        try? await live.authorize(connection: "db")
        return controller(actions, client: live)
    }

    /// The number step, reached over the session-aware client.
    private func atTheNumber(_ results: [Error?]) async -> MfaController? {
        live.scripted.enrollPhoneResults = results
        let sut = await liveController(textMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        return sut
    }

    private func enrollCalls() -> [StubEmbeddedAuthClient.Call] {
        live.calls.filter { if case .enrollPhone = $0 { true } else { false } }
    }

    private func transport(menu: @escaping ([NextAction]) -> [MfaFactorOffer] = { _ in [] })
        -> EmbeddedPhoneEnrollmentTransport {
        EmbeddedPhoneEnrollmentTransport(client: live, stager: EmbeddedMfaStager(delivery: delivery),
                                         gate: EmbeddedRequestGate(), menu: menu)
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
        #expect(list(sut)?.rows.map(\.title.english) == ["Phone"])
        #expect(list(sut)?.rows.map(\.actionTitle?.english) == ["Set up"], "a word, not a chevron")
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

    @Test func aNumberTheServerRejects_staysOnTheNumber_andAnotherCanBeSent() async {
        let sut = await atTheNumber([Fix.needs([Self.enrollMenu], subReason: "invalid_phone"),
                                     Fix.needs([Fix.verifySMS])])

        number(sut)?.submit("+15550000000")
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .invalidNumber)
        #expect(delegate.results.isEmpty)
        #expect(live.hasSession, "a refused number is a continuation: the sign-in is still open")

        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }
        #expect(enrollCalls() == [.enrollPhone("+15550000000", deliveryMethod: .text),
                                  .enrollPhone("+15551230000", deliveryMethod: .text)])
    }

    @Test func tooManyMessages_staysOnTheNumber_andTheSameNumberCanBeSentToLater() async {
        let sut = await atTheNumber([Fix.needs([Self.enrollMenu], subReason: "too_many_requests"),
                                     Fix.needs([Fix.verifySMS])])

        number(sut)?.submit("+15551230000")
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .tooManyRequests)
        #expect(live.hasSession)
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }
        #expect(enrollCalls().count == 2)
    }

    @Test func aDroppedConnection_staysOnTheNumber_andTheNextTryGoesThrough() async {
        let sut = await atTheNumber([Fix.network, Fix.needs([Fix.verifySMS])])

        number(sut)?.submit("+15551230000")
        await eventually { number(sut)?.requestError == .network }
        #expect(live.hasSession, "a network error keeps the sign-in")
        #expect(number(sut)?.isSending == false)

        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }
        #expect(enrollCalls().count == 2)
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
        let sut = await atTheNumber([Fix.needs([Fix.verifySMS]), Fix.needs([Fix.verifySMS])])
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        code(sut)?.resend()
        await eventually { enrollCalls().count == 2 }

        #expect(enrollCalls() == [.enrollPhone("+15551230000", deliveryMethod: .text),
                                  .enrollPhone("+15551230000", deliveryMethod: .text)])
        #expect(live.hasSession)
    }

    @Test func anExpiredCode_saysSo_andResendIsTheWayOn() async {
        let sut = await atTheNumber([Fix.needs([Fix.verifySMS]), Fix.needs([Fix.verifySMS])])
        live.scripted.verifyOtpResults = [.failure(Fix.needs([Fix.verifySMS], subReason: "enrollment_expired")),
                                          .success(Credentials())]
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        code(sut)?.submit("123456")
        await eventually { code(sut)?.isCodeExpired == true }

        #expect(delegate.results.isEmpty, "the flow goes on: the code step stays")
        #expect(code(sut)?.isVerifying == false)
        #expect(code(sut)?.canResend == true, "Resend is open at once")
        #expect(live.hasSession)

        code(sut)?.resend()
        await eventually { enrollCalls().count == 2 }
        await eventually { code(sut)?.isCodeExpired == false }
        code(sut)?.submit("123456")
        await eventually { delivery.delivered.count == 1 }
    }

    // MARK: The transport on its own

    @Test func verify_anExpiredEnrollment_isAnExpiredCode() async throws {
        try await live.authorize(connection: "db")
        live.scripted.verifyOtpResults = [.failure(Fix.needs([Fix.verifySMS], subReason: "enrollment_expired"))]

        await #expect(throws: MfaError.tokenExpired) { try await transport().verify(code: "123456") }
        #expect(live.hasSession, "the sign-in is still open: a new code can be sent")
        #expect(delivery.delivered.isEmpty)
    }

    @Test func verify_whenTheServerAsksForMore_isAnotherFactor() async throws {
        try await live.authorize(connection: "db")
        live.scripted.verifyOtpResults = [.failure(Fix.needs([Self.recovery]))]
        let next = MfaFactorOffer(id: "recoveryCodeEnrollment:0", factor: "recoveryCodeEnrollment", label: nil)

        let answer = try await transport(menu: { _ in [next] }).verify(code: "123456")

        #expect(answer == .anotherFactor([next]))
        #expect(delivery.delivered.isEmpty, "nothing is staged yet: the sign-in isn't finished")
    }

    @Test func send_whenTheUserLeftWhileItWaited_sendsNothing() async throws {
        try await live.authorize(connection: "db")

        await #expect(throws: CancellationError.self) {
            try await transport().sendCode(to: "+15551230000", while: { false })
        }
        #expect(live.calls == [.authorize(connection: "db")], "nothing went out")
    }

    @Test func verify_whenTheUserLeftWhileItWaited_sendsNothing() async throws {
        try await live.authorize(connection: "db")

        await #expect(throws: CancellationError.self) { try await transport().verify(code: "123456", while: { false }) }
        #expect(live.calls == [.authorize(connection: "db")], "nothing went out")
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
