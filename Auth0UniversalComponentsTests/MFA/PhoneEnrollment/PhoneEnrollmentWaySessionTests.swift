@testable import Auth0UniversalComponents
import Foundation
import Testing

/// Setting up a phone when the server lists more than one way to reach it: the step that asks, the choice that is
/// sent, and the code step that follows. A fake Core around the session, and a scripted server.
@Suite
@MainActor
struct PhoneEnrollmentWaySessionTests {

    private let clock = RecordingMfaClock()
    private let host = FakeHost()

    /// A ledger on a clock that stands still, so a wait never runs out.
    private func ledger() -> PhoneEnrollmentSendLedger {
        PhoneEnrollmentSendLedger(now: { Date(timeIntervalSince1970: 1_000_000) })
    }

    /// `clock` stands still, so the wait after a code never runs out unless a test says so.
    private func session(_ transport: ScriptedEnrollmentTransport, cooldown: Int = 0,
                         ledger: PhoneEnrollmentSendLedger? = nil,
                         ways: [PhoneEnrollmentWay] = [.text]) -> PhoneEnrollmentSession {
        clock.suspends = true
        host.canSwitch = true
        return PhoneEnrollmentSession(factor: .phoneEnrollment, transport: transport,
                                      policy: PhoneEnrollmentPolicy(resendCooldownSeconds: cooldown),
                                      clock: clock, host: host, ledger: ledger, ways: ways)
    }

    private func number(_ session: PhoneEnrollmentSession) -> PhoneEnrollmentModel? {
        session.model as? PhoneEnrollmentModel
    }

    private func code(_ session: PhoneEnrollmentSession) -> PhoneCodeChallengeModel? {
        session.model as? PhoneCodeChallengeModel
    }

    private func way(_ session: PhoneEnrollmentSession) -> PhoneEnrollmentWayModel? {
        session.model as? PhoneEnrollmentWayModel
    }

    /// A session whose server lists a text and a call, at the way step (the number was given).
    private func atTheWay(_ transport: ScriptedEnrollmentTransport, cooldown: Int = 0,
                          ledger: PhoneEnrollmentSendLedger? = nil) async -> PhoneEnrollmentSession {
        let sut = session(transport, cooldown: cooldown, ledger: ledger, ways: [.text, .voice])
        sut.start()
        number(sut)?.submit("+1 (555) 123-0000")
        await eventually { way(sut) != nil }
        return sut
    }

    @Test func aPhoneThatTakesOneWay_neverShowsTheWayStep_andSendsByThatWay() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = session(transport, ways: [.voice])
        sut.start()

        number(sut)?.submit("+15551230000")
        await eventually { code(sut) != nil }

        #expect(way(sut) == nil)
        #expect(transport.ways == [.voice])
        #expect(code(sut)?.delivery == .voice, "the code step says it was called")
    }

    @Test func aPhoneThatTakesBoth_asksAfterTheNumber_withNothingSentYet() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)

        #expect(number(sut) == nil)
        #expect(way(sut)?.ways == [.text, .voice])
        #expect(way(sut)?.initial == .text)
        #expect(way(sut)?.number == "+15551230000", "the number as it will be sent")
        #expect(way(sut)?.isSending == false)
        #expect(way(sut)?.canSwitch == true)
        #expect(transport.log.isEmpty, "choosing is not sending")
        #expect(host.events.isEmpty)
    }

    @Test(arguments: [PhoneEnrollmentWay.text, .voice])
    func theChosenWay_isTheWaySent_andTheCodeStepIsWordedForIt(chosen: PhoneEnrollmentWay) async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)

        way(sut)?.submit(chosen)
        await eventually { code(sut) != nil }

        #expect(transport.ways == [chosen])
        #expect(transport.log == ["send +15551230000"])
        #expect(code(sut)?.delivery == chosen.delivery)
        #expect(code(sut)?.destination == "+15551230000")
    }

    @Test func whileTheChosenWayIsSent_theWayStepStays_withTheProgressOnItsButton() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        transport.holdsSends = true

        way(sut)?.submit(.voice)
        await eventually { transport.log.count == 1 }

        #expect(way(sut)?.isSending == true)
        #expect(number(sut) == nil, "the sheet doesn't flip to the number step while it sends")
        #expect(PhoneEnrollmentFactor(transport: transport).isBusy(way(sut) ?? PhoneEnrollmentWayModel()))

        transport.release()
        await eventually { code(sut) != nil }
    }

    @Test func aSecondTapWhileSending_sendsNothingMore() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        transport.holdsSends = true
        let model = way(sut)

        model?.submit(.voice)
        model?.submit(.text)
        await eventually { transport.log.count == 1 }
        transport.release()
        await eventually { code(sut) != nil }

        #expect(transport.ways == [.voice])
    }

    @Test func aResend_goesTheSameWayAsTheFirstSend() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }

        code(sut)?.resend()
        await eventually { transport.log.count == 2 }

        #expect(transport.ways == [.voice, .voice])
    }

    @Test func aDroppedConnection_keepsTheWayStep_andTheSameChoiceCanBeSentAgain() async {
        let transport = ScriptedEnrollmentTransport(send: [.failure(.network), .success(.sent(canResend: true))])
        let sut = await atTheWay(transport)

        way(sut)?.submit(.voice)
        await eventually { way(sut)?.requestError == .network }
        #expect(way(sut)?.isSending == false)
        #expect(way(sut)?.initial == .voice, "the step opens on the last choice")
        #expect(host.events.isEmpty)

        way(sut)?.submit(.voice)
        await eventually { code(sut) != nil }
        #expect(transport.ways == [.voice, .voice])
        #expect(way(sut) == nil)
    }

    @Test func edit_goesBackToTheNumber_withItShown_andAnotherNumberAsksTheWayAgain() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)

        way(sut)?.edit()

        #expect(way(sut) == nil)
        #expect(number(sut)?.number == "+15551230000", "the number step shows what was typed")
        #expect(number(sut)?.ways == [.text, .voice])
        #expect(number(sut)?.isSending == false)

        number(sut)?.submit("+15559990000")
        await eventually { way(sut) != nil }
        #expect(way(sut)?.number == "+15559990000")
        #expect(transport.log.isEmpty)
    }

    @Test func aNumberTheServerRefuses_afterTheChoice_isShownOnTheNumberStep() async {
        let transport = ScriptedEnrollmentTransport(send: [.success(.rejected(.invalidNumber))])
        let sut = await atTheWay(transport)

        way(sut)?.submit(.text)
        await eventually { number(sut)?.problem != nil }

        #expect(number(sut)?.problem == .invalidNumber)
        #expect(way(sut) == nil)
        #expect(host.events.isEmpty)
    }

    @Test func theWaitAfterACode_holdsForACallToo_whateverWayWasUsedBefore() async {
        let transport = ScriptedEnrollmentTransport()
        let shared = ledger()
        let first = await atTheWay(transport, cooldown: 60, ledger: shared)
        way(first)?.submit(.text)
        await eventually { code(first) != nil }
        first.deactivate()

        let again = await atTheWay(transport, cooldown: 60, ledger: shared)
        way(again)?.submit(.voice)
        await settle()

        #expect(transport.log == ["send +15551230000"], "no call so soon after the text")
        #expect(way(again)?.problem == .tooManyRequests, "the way step stays, saying why")
        #expect(way(again)?.isSending == false)
        #expect(number(again) == nil)
        #expect(host.events.isEmpty)

        way(again)?.edit()
        #expect(number(again)?.problem == nil, "the number step starts clean")
    }

    @Test func leavingOnTheWayStep_stopsEverything() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        let stale = way(sut)

        sut.deactivate()
        stale?.submit(.voice)
        stale?.edit()
        await settle()

        #expect(transport.log.isEmpty)
        #expect(way(sut) != nil, "nothing moved")
        #expect(host.events.isEmpty)
    }

    @Test func leavingWhileTheChosenWayIsBeingSent_startsNoCodeStep_whenTheLateAnswerComes() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        transport.holdsSends = true
        way(sut)?.submit(.voice)
        await eventually { transport.log.count == 1 }

        sut.deactivate()
        transport.release()
        await settle()

        #expect(code(sut) == nil)
        #expect(host.events.isEmpty)
    }

    @Test func cancelAndWait_onTheWayStep_stopsEverything() async {
        let transport = ScriptedEnrollmentTransport()
        let sut = await atTheWay(transport)
        let stale = way(sut)

        await sut.cancelAndWait()
        stale?.submit(.text)
        await settle()

        #expect(transport.log.isEmpty)
        #expect(host.events.isEmpty)
    }

    @Test func theWayStepsButtons_reachTheCore() async {
        let sut = await atTheWay(ScriptedEnrollmentTransport())

        way(sut)?.switchFactor()
        way(sut)?.cancel()

        #expect(host.events == ["switch", "cancel"])
    }

    @Test func theNumberStep_ofAPhoneThatTakesOneWay_hasNothingKeptYet_andSaysWhichWays() {
        let sut = session(ScriptedEnrollmentTransport(), ways: [.voice])
        sut.start()

        #expect(number(sut)?.number == "")
        #expect(number(sut)?.ways == [.voice])
    }
}
