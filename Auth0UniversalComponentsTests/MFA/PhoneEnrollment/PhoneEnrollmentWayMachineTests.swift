@testable import Auth0UniversalComponents
import Testing

/// The decisions of the way step: whether the user is asked, what is sent, Edit, and what a failure or a limit after a
/// choice does. Pure: no UI, no network.
@Suite
struct PhoneEnrollmentWayMachineTests {

    private func run(_ events: [PhoneEnrollmentEvent], from state: PhoneEnrollmentState = PhoneEnrollmentState())
        -> (PhoneEnrollmentState, [PhoneEnrollmentEffect]) {
        var current = state
        var all: [PhoneEnrollmentEffect] = []
        for event in events {
            let (next, effects) = PhoneEnrollmentMachine.reduce(current, event)
            current = next
            all += effects
        }
        return (current, all)
    }

    private static let both = PhoneEnrollmentState(ways: [.text, .voice])
    private static let callOnly = PhoneEnrollmentState(ways: [.voice])

    @Test func aStateStartsOnTheWayTheRuleSaysFirst() {
        #expect(PhoneEnrollmentState().way == .text)
        #expect(Self.both.way == .text)
        #expect(Self.callOnly.way == .voice)
    }

    @Test func twoWays_afterTheNumber_theUserIsAsked_andNothingIsSent() {
        let (state, effects) = run([.submit("+1 555 123 0000")], from: Self.both)

        #expect(state.phase == .choosingWay)
        #expect(state.number == "+15551230000")
        #expect(state.epoch == 0, "no request began")
        #expect(effects.isEmpty)
    }

    @Test func oneWay_afterTheNumber_goesStraightToSending_byThatWay() {
        let (state, effects) = run([.submit("+15551230000")], from: Self.callOnly)

        #expect(state.phase == .sending)
        #expect(effects == [.send(number: "+15551230000", way: .voice, epoch: 1)],
                "a phone that only takes a call is called")
    }

    @Test(arguments: [PhoneEnrollmentWay.text, .voice])
    func theChosenWay_isTheWaySent(way: PhoneEnrollmentWay) {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(way)], from: Self.both)

        #expect(state.phase == .sending)
        #expect(state.way == way)
        #expect(effects == [.send(number: "+15551230000", way: way, epoch: 1)])
    }

    @Test func theSentWay_isHandedToTheCodeStep() {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(.voice), .sent(canResend: true, epoch: 1)],
                                   from: Self.both)

        #expect(state.phase == .codeStage)
        #expect(effects.last == .startCode(number: "+15551230000", way: .voice, canResend: true))
    }

    @Test func aNumberTheMachineRefuses_neverReachesTheWayStep() {
        let (state, effects) = run([.submit("12")], from: Self.both)

        #expect(state.phase == .entering)
        #expect(state.problem == .invalidNumber)
        #expect(effects.isEmpty)
    }

    @Test func aChoiceOnAPhoneThatWasNeverAsked_isIgnored() {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(.voice)],
                                   from: PhoneEnrollmentState(ways: [.text]))

        #expect(state.phase == .sending, "a text-only phone was sent at once; the late choice changes nothing")
        #expect(effects.count == 1)
        #expect(state.way == .text)
    }

    @Test func choosingBeforeAnyNumber_isIgnored() {
        let (state, effects) = run([.chooseWay(.voice)], from: Self.both)

        #expect(state.phase == .entering)
        #expect(state.way == .text)
        #expect(effects.isEmpty)
    }

    @Test func choosingTwice_sendsOnce() {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(.voice), .chooseWay(.text)], from: Self.both)

        #expect(state.way == .voice)
        #expect(effects == [.send(number: "+15551230000", way: .voice, epoch: 1)])
    }

    @Test(arguments: [false, true])
    func aWayChosenWhileSending_orAfterTheCodeStepStarted_isIgnored(codeStarted: Bool) {
        var events: [PhoneEnrollmentEvent] = [.submit("+15551230000"), .chooseWay(.text)]
        if codeStarted { events.append(.sent(canResend: true, epoch: 1)) }
        let (before, _) = run(events, from: Self.both)
        let (late, effects) = run([.chooseWay(.voice)], from: before)

        #expect(before.phase == (codeStarted ? .codeStage : .sending))
        #expect(late == before)
        #expect(effects.isEmpty)
    }

    // MARK: Edit

    @Test func edit_goesBackToTheNumber_withItKept_andNothingSent() {
        let (state, effects) = run([.submit("+15551230000"), .editNumber], from: Self.both)

        #expect(state.phase == .entering)
        #expect(state.number == "+15551230000")
        #expect(effects.isEmpty)
    }

    @Test func aNewNumberAfterEdit_asksTheWayAgain_andKeepsTheLastChoice() {
        let (edited, _) = run([.submit("+15551230000"), .chooseWay(.voice), .failed(.network, epoch: 1), .editNumber],
                              from: Self.both)
        let (again, effects) = run([.submit("+15559990000")], from: edited)

        #expect(again.phase == .choosingWay)
        #expect(again.number == "+15559990000")
        #expect(again.way == .voice, "the step opens on the last choice")
        #expect(effects.isEmpty)
    }

    @Test func edit_clearsTheConnectionError() {
        let (state, _) = run([.submit("+15551230000"), .chooseWay(.text), .failed(.network, epoch: 1), .editNumber],
                             from: Self.both)

        #expect(state.requestError == nil)
    }

    @Test(arguments: ["entering", "sending", "codeStage"])
    func edit_isIgnoredOutsideTheWayStep(phase: String) {
        var events: [PhoneEnrollmentEvent] = []
        switch phase {
        case "sending": events = [.submit("+15551230000"), .chooseWay(.text)]
        case "codeStage": events = [.submit("+15551230000"), .chooseWay(.text), .sent(canResend: true, epoch: 1)]
        default: break
        }
        let (before, _) = run(events, from: Self.both)
        let (after, effects) = run([.editNumber], from: before)

        #expect(after == before)
        #expect(effects.isEmpty)
    }

    @Test func edit_afterDeactivate_isIgnored() {
        let (state, _) = run([.submit("+15551230000"), .deactivate, .editNumber], from: Self.both)

        #expect(state.phase == .choosingWay)
    }

    @Test func aWayChosenAfterDeactivate_isNotSent() {
        let (state, effects) = run([.submit("+15551230000"), .deactivate, .chooseWay(.voice)], from: Self.both)

        #expect(state.phase == .choosingWay)
        #expect(effects.isEmpty)
    }

    // MARK: When the send fails after a choice

    @Test func aDroppedConnection_returnsToTheWayStep_withTheChoiceKept_andRetryResends() {
        let (dropped, _) = run([.submit("+15551230000"), .chooseWay(.voice), .failed(.network, epoch: 1)],
                               from: Self.both)

        #expect(dropped.phase == .choosingWay, "the sheet stays")
        #expect(dropped.requestError == .network)
        #expect(dropped.way == .voice)

        let (retry, effects) = run([.chooseWay(.voice)], from: dropped)
        #expect(retry.requestError == nil, "cleared when the next request starts")
        #expect(effects == [.send(number: "+15551230000", way: .voice, epoch: 2)])
    }

    @Test func aLimit_afterAChoice_returnsToTheWayStep_withTheLimit_andTheSameChoiceCanBeRetried() {
        let (limited, effects) = run([.submit("+15551230000"), .chooseWay(.voice),
                                      .rejected(.tooManyRequests, epoch: 1)], from: Self.both)

        #expect(limited.phase == .choosingWay, "a limit says nothing against the number")
        #expect(limited.problem == .tooManyRequests)
        #expect(limited.way == .voice)
        #expect(effects.count == 1, "only the send: nothing more was started")

        let (retry, again) = run([.chooseWay(.voice)], from: limited)
        #expect(retry.problem == nil, "cleared when the next request starts")
        #expect(again == [.send(number: "+15551230000", way: .voice, epoch: 2)])
    }

    @Test func aLimit_afterAChoice_isClearedByEdit_soTheNumberStepStartsClean() {
        let (state, _) = run([.submit("+15551230000"), .chooseWay(.text), .rejected(.tooManyRequests, epoch: 1),
                              .editNumber], from: Self.both)

        #expect(state.phase == .entering)
        #expect(state.problem == nil)
    }

    @Test func aLimitAboutAnEarlierChoice_isDropped() {
        let (state, _) = run([.submit("+15551230000"), .chooseWay(.text), .failed(.network, epoch: 1),
                              .chooseWay(.text), .rejected(.tooManyRequests, epoch: 1)], from: Self.both)

        #expect(state.phase == .sending)
        #expect(state.problem == nil)
    }

    @Test func aRefusedNumber_afterAChoice_goesBackToTheNumber_withTheReason() {
        let (state, _) = run([.submit("+15550000000"), .chooseWay(.text), .rejected(.invalidNumber, epoch: 1)],
                             from: Self.both)

        #expect(state.phase == .entering)
        #expect(state.problem == .invalidNumber)
    }

    @Test(arguments: [MfaError.tokenInvalid, .tooManyAttempts, .unexpected(nil)])
    func anEndingFailure_afterAChoice_endsTheFactor(error: MfaError) {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(.text), .failed(error, epoch: 1)],
                                   from: Self.both)

        #expect(state.phase == .finished)
        #expect(effects.last == .fail(error))
    }

    @Test func anAnswerAboutAnEarlierChoice_isDropped() {
        let (state, effects) = run([.submit("+15551230000"), .chooseWay(.text), .failed(.network, epoch: 1),
                                    .chooseWay(.voice), .sent(canResend: true, epoch: 1)], from: Self.both)

        #expect(state.phase == .sending, "the call is still being asked for")
        #expect(!effects.contains { if case .startCode = $0 { true } else { false } })
    }

    @Test func aWayStepThatAsksIs_whatTheStateSays() {
        #expect(!PhoneEnrollmentState().asksForWay)
        #expect(!Self.callOnly.asksForWay)
        #expect(Self.both.asksForWay)
    }
}
