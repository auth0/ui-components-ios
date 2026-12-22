@testable import Auth0UniversalComponents
import Foundation
import Testing

@MainActor
final class ScriptedEnrollmentTransport: PhoneEnrollmentTransport {
    var sends: [Result<PhoneEnrollmentSend, MfaError>]
    var verifies: [Result<PhoneEnrollmentVerification, MfaError>]
    private(set) var log: [String] = []
    /// Holds each send until `release()`, like a request still on the wire.
    var holdsSends = false
    private var gates: [CheckedContinuation<Void, Never>] = []

    init(send: [Result<PhoneEnrollmentSend, MfaError>] = [],
         verify: [Result<PhoneEnrollmentVerification, MfaError>] = []) {
        sends = send
        verifies = verify
    }

    /// The way each send asked for, in order.
    private(set) var ways: [PhoneEnrollmentWay] = []

    func sendCode(to number: String, via way: PhoneEnrollmentWay,
                  while isWanted: () -> Bool) async throws -> PhoneEnrollmentSend {
        log.append("send \(number)")
        ways.append(way)
        if holdsSends { await withCheckedContinuation { gates.append($0) } }
        return try (sends.isEmpty ? .success(.sent(canResend: true)) : sends.removeFirst()).get()
    }

    func release() {
        let waiting = gates
        gates = []
        waiting.forEach { $0.resume() }
    }

    func verify(code: String, while isWanted: () -> Bool) async throws -> PhoneEnrollmentVerification {
        log.append("verify \(code)")
        return try (verifies.isEmpty ? .success(.verified) : verifies.removeFirst()).get()
    }
}

/// Setting up a phone on its own, with a fake Core around it.
@Suite
@MainActor
// swiftlint:disable:next type_body_length
struct PhoneEnrollmentSessionTests {

    private final class Wall {
        var now = Date(timeIntervalSince1970: 1_000_000)
    }

    private let clock = RecordingMfaClock()
    private let host = FakeHost()
    private let wall = Wall()

    /// A ledger on the test's own clock, so a wait can be run out without waiting.
    private func ledger() -> PhoneEnrollmentSendLedger { PhoneEnrollmentSendLedger(now: { [wall] in wall.now }) }

    /// `clock` stands still unless a test passes one that ticks.
    private func session(_ transport: ScriptedEnrollmentTransport, cooldown: Int = 0, clock ticking: MfaClock? = nil,
                         ledger: PhoneEnrollmentSendLedger? = nil,
                         ways: [PhoneEnrollmentWay] = [.text]) -> PhoneEnrollmentSession {
        clock.suspends = true
        host.canSwitch = true
        return PhoneEnrollmentSession(factor: .phoneEnrollment, transport: transport,
                                      policy: PhoneEnrollmentPolicy(resendCooldownSeconds: cooldown),
                                      clock: ticking ?? clock, host: host, ledger: ledger, ways: ways)
    }

    private func number(_ session: PhoneEnrollmentSession) -> PhoneEnrollmentModel? {
        session.model as? PhoneEnrollmentModel
    }

    private func code(_ session: PhoneEnrollmentSession) -> PhoneCodeChallengeModel? {
        session.model as? PhoneCodeChallengeModel
    }

    private func reachTheCode(_ transport: ScriptedEnrollmentTransport, cooldown: Int = 0,
                              clock ticking: MfaClock? = nil,
                              ledger: PhoneEnrollmentSendLedger? = nil) async -> PhoneEnrollmentSession {
        let sut = session(transport, cooldown: cooldown, clock: ticking, ledger: ledger)
        sut.start()
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }
        return sut
    }

    @Test func itStartsOnTheNumber_withSomewhereToGoBack() {
        let sut = session(ScriptedEnrollmentTransport())
        sut.start()

        #expect(number(sut)?.isSending == false)
        #expect(number(sut)?.canSwitch == true)
    }

    @Test func aNumber_isSent_thenTheCodeStepShowsWhereItWentWithResendAvailable() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = session(transport)
        sut.start()

        number(sut)?.submit("+1 (555) 123-0000")
        #expect(number(sut)?.isSending == true)
        await eventually { code(sut) != nil }

        #expect(transport.log == ["send +15551230000"])
        #expect(code(sut)?.destination == "+15551230000")
        #expect(code(sut)?.canResend == true)
        #expect(code(sut)?.canSwitch == true, "the close button of the code sheet goes back to the list")
        #expect(host.events.isEmpty, "the first code was sent with the number, not sent again")
    }

    @Test func aNumberTheServerRefuses_stayOnTheNumber_withTheReason() async {
        let transport = ScriptedEnrollmentTransport(send: [.success(.rejected(.invalidNumber))])
        let sut = session(transport)
        sut.start()

        number(sut)?.submit("+15550000000")
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .invalidNumber)
        #expect(number(sut)?.isSending == false)
        #expect(host.events.isEmpty)
    }

    @Test func aDroppedConnection_staysOnTheNumber_andTheNextTryGoesThrough() async {
        let transport = ScriptedEnrollmentTransport(send: [.failure(.network), .success(.sent(canResend: false))])
        let sut = session(transport)
        sut.start()

        number(sut)?.submit("+15551230000")
        await eventually { number(sut)?.requestError == .network }
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        #expect(transport.log == ["send +15551230000", "send +15551230000"])
        #expect(code(sut)?.canResend == false)
    }

    @Test func anEndingFailure_isReportedToTheCore() async {
        let transport = ScriptedEnrollmentTransport(send: [.failure(.tokenInvalid)])
        let sut = session(transport)
        sut.start()

        number(sut)?.submit("+15551230000")
        await eventually { host.events == ["failed"] }

        #expect(host.errors == [.tokenInvalid])
    }

    @Test func theRightCode_reportsCompleted() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport)

        code(sut)?.submit("123456")
        await eventually { host.events == ["completed"] }

        #expect(transport.log == ["send +15551230000", "verify 123456"])
    }

    @Test func aWrongCode_staysOnTheCodeStep_thenTheRightOneCompletes() async {
        let transport = ScriptedEnrollmentTransport(verify: [.success(.rejected(canResend: true)), .success(.verified)])
        let sut = await reachTheCode(transport)

        code(sut)?.submit("000000")
        await eventually { code(sut)?.isCodeRejected == true }
        #expect(host.events.isEmpty)

        code(sut)?.submit("123456")
        await eventually { host.events == ["completed"] }
    }

    @Test func whenTheServerAsksForMoreAfterTheCode_theCoreIsToldWhatItAsks() async {
        let more = scriptedOffer("recoveryCodeEnrollment:0", factor: "recoveryCodeEnrollment")
        let transport = ScriptedEnrollmentTransport(verify: [.success(.anotherFactor([more]))])
        let sut = await reachTheCode(transport)

        code(sut)?.submit("123456")
        await eventually { host.events == ["menu"] }

        #expect(host.offers == [[more]])
    }

    @Test func resend_sendsToTheSameNumberAgain() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport)

        code(sut)?.resend()
        await eventually { transport.log.count == 2 }

        #expect(transport.log == ["send +15551230000", "send +15551230000"])
        #expect(host.events.isEmpty)
    }

    @Test func tooManyResends_keepTheCodeStep_andSayTooManyRequests() async {
        let transport = ScriptedEnrollmentTransport(
            send: [.success(.sent(canResend: true)), .success(.rejected(.tooManyRequests))])
        let sut = await reachTheCode(transport)

        code(sut)?.resend()
        await eventually { code(sut)?.requestError != nil }

        #expect(code(sut)?.requestError == .tooManyAttempts)
        #expect(host.events.isEmpty, "the code on the phone is still good")
    }

    @Test func cancelAndWait_stopsEverything() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport)

        await sut.cancelAndWait()
        code(sut)?.submit("123456")
        code(sut)?.resend()
        await settle()

        #expect(transport.log == ["send +15551230000"], "nothing is sent after the flow is over")
        #expect(host.events.isEmpty, "nothing reaches the Core after the flow is over")
    }

    // MARK: The wait before another code

    @Test func theCodeStep_opensWithTheWait_andResendIsIgnoredUntilItIsOver() async {
        let transport = ScriptedEnrollmentTransport()
        let ticking = ManualMfaClock()
        let sut = await reachTheCode(transport, cooldown: 60, clock: ticking)
        #expect(code(sut)?.resendAvailableIn == 60)

        code(sut)?.resend()
        await settle()
        #expect(transport.log == ["send +15551230000"], "exactly one send: the code that went with the number")

        for _ in 0..<60 { await ticking.advance() }
        await eventually { code(sut)?.resendAvailableIn == 0 }
        code(sut)?.resend()
        await eventually { transport.log.count == 2 }
        #expect(transport.log == ["send +15551230000", "send +15551230000"])
    }

    @Test func closingTheSheetAndOpeningItAgain_doesNotSendToTheSameNumberBeforeTheWaitIsOver() async {
        let transport = ScriptedEnrollmentTransport()
        let shared = ledger()
        let first = await reachTheCode(transport, cooldown: 60, ledger: shared)
        first.deactivate()

        let again = session(transport, cooldown: 60, ledger: shared)
        again.start()
        number(again)?.submit("+1 (555) 123-0000")
        await settle()

        #expect(transport.log == ["send +15551230000"], "no second text")
        #expect(number(again)?.problem == .tooManyRequests)
        #expect(number(again)?.isSending == false)
        #expect(host.events.isEmpty, "the flow goes on: the user can wait, or correct the number")
    }

    @Test func aCorrectedNumber_isNotHeldBack_byTheWaitOfTheOneBefore() async {
        let transport = ScriptedEnrollmentTransport()
        let shared = ledger()
        let first = await reachTheCode(transport, cooldown: 60, ledger: shared)
        first.deactivate()

        let again = session(transport, cooldown: 60, ledger: shared)
        again.start()
        number(again)?.submit("+15559990000")
        await eventually { code(again) != nil }

        #expect(transport.log == ["send +15551230000", "send +15559990000"])
    }

    @Test func whenTheWaitIsOver_theSameNumberCanBeSentToAgain() async {
        let transport = ScriptedEnrollmentTransport()
        let shared = ledger()
        let first = await reachTheCode(transport, cooldown: 60, ledger: shared)
        first.deactivate()
        wall.now.addTimeInterval(61)

        let again = session(transport, cooldown: 60, ledger: shared)
        again.start()
        number(again)?.submit("+15551230000")
        await eventually { code(again) != nil }

        #expect(transport.log == ["send +15551230000", "send +15551230000"])
    }

    @Test func aSendThatFailedBeforeTheServerAnswered_leavesNoWait() async {
        let transport = ScriptedEnrollmentTransport(send: [.failure(.network)])
        let shared = ledger()
        let sut = session(transport, cooldown: 60, ledger: shared)
        sut.start()

        number(sut)?.submit("+15551230000")
        await eventually { number(sut)?.requestError == .network }
        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        #expect(transport.log == ["send +15551230000", "send +15551230000"], "the retry goes through")
    }

    @Test func aNumberTheServerRefused_leavesNoWait() async {
        let transport = ScriptedEnrollmentTransport(send: [.success(.rejected(.invalidNumber))])
        let sut = session(transport, cooldown: 60, ledger: ledger())
        sut.start()

        number(sut)?.submit("+15550000000")
        await eventually { number(sut)?.problem == .invalidNumber }
        number(sut)?.submit("+15550000000")
        await eventually { code(sut) != nil }

        #expect(transport.log.count == 2, "no text went out, so nothing is waited for")
    }

    // MARK: A request in flight

    @Test func aResendInFlight_isResending_andTheFactorIsBusy_untilTheAnswerComes() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport)
        let factor = PhoneEnrollmentFactor(transport: transport)
        #expect(code(sut)?.isResending == false)
        #expect(code(sut).map { factor.isBusy($0) } == false)

        transport.holdsSends = true
        code(sut)?.resend()
        await eventually { transport.log.count == 2 }

        let resending = code(sut)
        #expect(resending?.isResending == true)
        #expect(resending?.isVerifying == false)
        #expect(resending?.canResend == false)
        #expect(resending.map { factor.isBusy($0) } == true, "the sheet can't be swiped away mid-resend")

        transport.release()
        await eventually { code(sut)?.isResending == false }
        #expect(code(sut).map { factor.isBusy($0) } == false)
    }

    @Test func leavingWhileAResendIsInFlight_dropsItsAnswer_andSendsNothingElse() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport)
        transport.holdsSends = true
        code(sut)?.resend()
        await eventually { transport.log.count == 2 }

        sut.deactivate()
        transport.release()
        await settle()

        #expect(transport.log.count == 2)
        #expect(host.events.isEmpty)
    }

    @Test func leavingWhileTheNumberIsBeingSent_startsNoCodeStep_whenTheLateAnswerComes() async {
        let transport = ScriptedEnrollmentTransport()
        transport.holdsSends = true
        let shared = ledger()
        let sut = session(transport, cooldown: 60, ledger: shared)
        sut.start()
        number(sut)?.submit("+15551230000")
        await eventually { transport.log.count == 1 }

        sut.deactivate()
        transport.release()
        await settle()

        #expect(code(sut) == nil, "no code step for a sheet that is gone")
        #expect(host.events.isEmpty)
        #expect(shared.isWaiting(for: "+15551230000", cooldownSeconds: 60), "the text did go out: its wait counts")
    }

    @Test func leavingOnTheCodeStep_stopsEverything() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await reachTheCode(transport, cooldown: 0)
        let stale = code(sut)

        sut.deactivate()
        stale?.submit("123456")
        stale?.resend()
        await settle()

        #expect(transport.log == ["send +15551230000"])
        #expect(host.events.isEmpty)
    }
}
