@testable import Auth0UniversalComponents
import Testing

/// A transport that answers from a script, and can hold a request where it is until told to answer.
@MainActor
private final class ScriptedTotpEnrollmentTransport: TotpEnrollmentTransport {
    var starts: [Result<TotpEnrollmentKey, MfaError>]
    var confirms: [Result<TotpEnrollmentConfirmation, MfaError>]
    private(set) var log: [String] = []
    var holdsConfirm = false
    private var held: CheckedContinuation<Void, Never>?

    init(start: [Result<TotpEnrollmentKey, MfaError>] = [],
         confirm: [Result<TotpEnrollmentConfirmation, MfaError>] = []) {
        starts = start
        confirms = confirm
    }

    func start(while isWanted: () -> Bool) async throws -> TotpEnrollmentKey {
        log.append("start")
        return try starts.removeFirst().get()
    }

    func confirm(code: String, while isWanted: () -> Bool) async throws -> TotpEnrollmentConfirmation {
        log.append("confirm \(code)")
        if holdsConfirm { await withCheckedContinuation { held = $0 } }
        return try (confirms.isEmpty ? .success(.verified) : confirms.removeFirst()).get()
    }

    func letItAnswer() {
        held?.resume()
        held = nil
    }
}

/// The authenticator app set-up on its own, with a fake Core around it.
@Suite
@MainActor
struct TotpEnrollmentSessionTests {

    private let key = TotpEnrollmentKey(uri: "otpauth://totp/A:b?secret=S", secret: "S", issuer: "A", accountName: "b")
    private let host = FakeHost()

    private func session(_ transport: ScriptedTotpEnrollmentTransport) -> TotpEnrollmentSession {
        TotpEnrollmentSession(transport: transport, host: host)
    }

    private func model(_ session: TotpEnrollmentSession) -> TotpEnrollmentModel? {
        session.model as? TotpEnrollmentModel
    }

    @Test func thereIsNothingToShow_untilTheKeyArrives_andThenTheKeyIs() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)])
        let sut = session(transport)
        #expect(sut.model == nil)

        sut.start()
        #expect(sut.model == nil, "the Core's loading screen stands in while the key is on its way")
        await eventually { model(sut)?.key == key }

        #expect(model(sut)?.codeLength == 6)
        #expect(model(sut)?.isBusy == false)
        #expect(transport.log == ["start"])
    }

    @Test func aLostConnectionAskingForTheKey_keepsTheSheet_andTryAgainShowsTheKey() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.failure(.network), .success(key)])
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.requestError == .network }
        #expect(model(sut)?.key == nil)
        #expect(host.events.isEmpty, "the flow isn't over")

        model(sut)?.retry()
        await eventually { model(sut)?.key == key }

        #expect(transport.log == ["start", "start"])
        #expect(host.events.isEmpty)
    }

    @Test func anyOtherFailureAskingForTheKey_endsTheFlow() async {
        let sut = session(ScriptedTotpEnrollmentTransport(start: [.failure(.tokenInvalid)]))
        sut.start()

        await eventually { host.events == ["failed"] }

        #expect(host.errors == [.tokenInvalid])
    }

    @Test func aCode_isCheckedOnce_andTheRightOneCompletes() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)], confirm: [.success(.verified)])
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.key == key }

        model(sut)?.proceed()
        model(sut)?.submit("123456")
        await eventually { host.events == ["completed"] }

        #expect(transport.log == ["start", "confirm 123456"])
    }

    @Test func aCodeThatIsNotSixDigits_isNotSent() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)])
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.key == key }

        model(sut)?.proceed()
        model(sut)?.submit("12 456")

        #expect(transport.log == ["start"])
    }

    @Test func aWrongCode_keepsTheSheet_withTheKeyAndTheRejection() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)], confirm: [.success(.rejected)])
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.key == key }

        model(sut)?.proceed()
        model(sut)?.submit("123456")
        await eventually { model(sut)?.isCodeRejected == true }

        #expect(model(sut)?.key == key)
        #expect(model(sut)?.isBusy == false)
        #expect(host.events.isEmpty)
    }

    @Test func aCodeThatAsksForMore_handsOverTheOffers() async {
        let more = [MfaFactorOffer(id: "recovery_code_enrollment:0", factor: .recoveryCodeEnrollment, label: nil)]
        let sut = session(ScriptedTotpEnrollmentTransport(start: [.success(key)],
                                                          confirm: [.success(.anotherFactor(more))]))
        sut.start()
        await eventually { model(sut)?.key == key }

        model(sut)?.proceed()
        model(sut)?.submit("123456")
        await eventually { host.events == ["menu"] }

        #expect(host.offers == [more])
    }

    @Test func theSheetCannotBeLeft_whileACodeIsBeingChecked_butCanBeOtherwise() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)], confirm: [.success(.verified)])
        transport.holdsConfirm = true
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.key == key }
        model(sut)?.switchFactor()
        #expect(host.events == ["switch"], "free to go back while nothing is running")

        model(sut)?.proceed()
        model(sut)?.submit("123456")
        await eventually { model(sut)?.isBusy == true }
        model(sut)?.switchFactor()
        #expect(host.events == ["switch"], "a late close during the check does nothing")

        transport.letItAnswer()
        await eventually { host.events.contains("completed") }
    }

    @Test func afterTheFlowIsOver_nothingMoreIsSentOrReported() async {
        let transport = ScriptedTotpEnrollmentTransport(start: [.success(key)])
        let sut = session(transport)
        sut.start()
        await eventually { model(sut)?.key == key }
        let shown = model(sut)

        await sut.cancelAndWait()
        shown?.submit("123456")

        #expect(transport.log == ["start"])
        #expect(host.events.isEmpty)
    }
}
