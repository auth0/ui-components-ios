@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// Setting up a phone over Embedded Login when the server can text and call: the way step, the call that is sent, and
/// the code step that follows. The session-aware client loses its sign-in the way the SDK does, so a retry that would
/// find a dead one fails here.
@Suite
@MainActor
struct EmbeddedPhoneEnrollmentWayTests {

    private typealias Fix = EmbeddedAuthFixtures

    private static let enrollMenu: [String: Any] = ["action": "action:enroll:phone:v1",
                                                    "delivery_methods": ["text", "voice"]]

    private let client = StubEmbeddedAuthClient()
    private let live = SessionAwareEmbeddedAuthClient()
    private let delivery = StubCredentialsDelivery()
    private let delegate = RecordingDelegate()

    /// A phone the server can text and call: the user is asked how.
    private let bothMenu: [NextAction] = [.enrollPhone(deliveryMethods: [.text, .voice])]
    private let callMenu: [NextAction] = [.enrollPhone(deliveryMethods: [.voice])]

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

    private func enrollCalls() -> [StubEmbeddedAuthClient.Call] {
        live.calls.filter { if case .enrollPhone = $0 { true } else { false } }
    }

    private func way(_ controller: MfaController?) -> PhoneEnrollmentWayModel? {
        if case let .factor(step)? = controller?.step { return step.model as? PhoneEnrollmentWayModel }
        return nil
    }

    /// The way step, reached over the session-aware client, with the number given.
    private func atTheWay(_ results: [Error?]) async -> MfaController? {
        live.scripted.enrollPhoneResults = results
        let sut = await liveController(bothMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+1 555 123 0000")
        await eventually { way(sut) != nil }
        return sut
    }

    @Test func aPhoneThatTakesBoth_asksHow_andACallIsSentAsACall_thenTheCodeIsTheCallsCode() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifyVoice])]
        let sut = controller(bothMenu)
        #expect(list(sut)?.rows.first?.subtitle == "Get a code by text message or call")

        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+1 555 123 0000")
        await eventually { way(sut) != nil }
        #expect(client.calls.isEmpty, "nothing is sent until the user chooses")
        #expect(way(sut)?.ways == [.text, .voice])

        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }
        #expect(client.calls == [.enrollPhone("+15551230000", deliveryMethod: .voice)])
        #expect(code(sut)?.delivery == .voice)

        code(sut)?.submit("123456")
        await eventually { delivery.delivered.count == 1 }
        #expect(client.calls.last == .verifyOtp(code: "123456", type: .oob))
        await eventually { delegate.results.count == 1 }
        #expect(delegate.results == [.completed])
    }

    @Test func aPhoneThatTakesBoth_canBeTexted() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifySMS])]
        let sut = controller(bothMenu)
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        number(sut)?.submit("+15551230000")
        await eventually { way(sut) != nil }

        way(sut)?.submit(.text)
        await eventually { code(sut) != nil }

        #expect(client.calls == [.enrollPhone("+15551230000", deliveryMethod: .text)])
        #expect(code(sut)?.delivery == .text)
    }

    @Test func aPhoneThatOnlyTakesACall_isNotAsked_andIsCalled() async {
        client.enrollPhoneResults = [Fix.needs([Fix.verifyVoice])]
        let sut = controller(callMenu)
        #expect(list(sut)?.rows.first?.subtitle == "Get a code by phone call")
        list(sut)?.select("phoneEnrollment:0")
        await eventually { number(sut) != nil }
        #expect(number(sut)?.ways == [.voice])

        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        #expect(way(sut) == nil)
        #expect(client.calls == [.enrollPhone("+15551230000", deliveryMethod: .voice)])
        #expect(code(sut)?.delivery == .voice)
    }

    @Test func aResendOfACall_isACallAgain() async {
        let sut = await atTheWay([Fix.needs([Fix.verifyVoice]), Fix.needs([Fix.verifyVoice])])
        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }

        code(sut)?.resend()
        await eventually { enrollCalls().count == 2 }

        #expect(enrollCalls() == [.enrollPhone("+15551230000", deliveryMethod: .voice),
                                  .enrollPhone("+15551230000", deliveryMethod: .voice)])
        #expect(live.hasSession)
    }

    @Test func aDroppedConnection_onTheWayStep_staysThere_andTheSameChoiceGoesThrough() async {
        let sut = await atTheWay([Fix.network, Fix.needs([Fix.verifyVoice])])

        way(sut)?.submit(.voice)
        await eventually { way(sut)?.requestError == .network }
        #expect(live.hasSession, "a network error keeps the sign-in")
        #expect(way(sut)?.isSending == false)

        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }
        #expect(enrollCalls() == [.enrollPhone("+15551230000", deliveryMethod: .voice),
                                  .enrollPhone("+15551230000", deliveryMethod: .voice)])
    }

    @Test func aNumberTheServerRejects_afterTheChoice_goesBackToTheNumber_andAnotherCanBeSent() async {
        let sut = await atTheWay([Fix.needs([Self.enrollMenu], subReason: "invalid_phone"),
                                  Fix.needs([Fix.verifyVoice])])

        way(sut)?.submit(.voice)
        await eventually { number(sut)?.problem != nil }
        #expect(number(sut)?.problem == .invalidNumber)
        #expect(live.hasSession, "a refused number is a continuation: the sign-in is still open")

        number(sut)?.submit("+15559990000")
        await eventually { way(sut) != nil }
        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }
        #expect(enrollCalls() == [.enrollPhone("+15551230000", deliveryMethod: .voice),
                                  .enrollPhone("+15559990000", deliveryMethod: .voice)])
    }

    @Test func aLimitFromTheServer_afterTheChoice_staysOnTheWayStep_andTheSameChoiceCanBeSentAgain() async {
        let sut = await atTheWay([Fix.needs([Self.enrollMenu], subReason: "too_many_requests"),
                                  Fix.needs([Fix.verifyVoice])])

        way(sut)?.submit(.voice)
        await eventually { way(sut)?.problem != nil }

        #expect(way(sut)?.problem == .tooManyRequests)
        #expect(way(sut)?.isSending == false)
        #expect(number(sut) == nil)
        #expect(live.hasSession, "a limit is a continuation: the sign-in is still open")

        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }
        #expect(enrollCalls() == [.enrollPhone("+15551230000", deliveryMethod: .voice),
                                  .enrollPhone("+15551230000", deliveryMethod: .voice)])
    }

    @Test func edit_goesBackToTheNumber_withoutSendingAnything() async {
        let sut = await atTheWay([])

        way(sut)?.edit()

        #expect(number(sut)?.number == "+15551230000")
        #expect(enrollCalls().isEmpty)
        #expect(delegate.results.isEmpty)
    }

    @Test func closingTheWayStep_goesBackToTheList() async {
        let sut = await atTheWay([])

        way(sut)?.switchFactor()

        #expect(list(sut) != nil)
        #expect(enrollCalls().isEmpty)
    }
}
