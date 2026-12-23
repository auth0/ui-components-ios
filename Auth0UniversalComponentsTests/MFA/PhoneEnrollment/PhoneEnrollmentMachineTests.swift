@testable import Auth0UniversalComponents
import Testing

@Suite
struct PhoneEnrollmentMachineTests {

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

    // MARK: The number

    @Test(arguments: [("+15551230000", "+15551230000"), ("+1 (555) 123-0000", "+15551230000"),
                      ("+44 20 7946 0958", "+442079460958"), ("+91.00000.00000", "+910000000000"),
                      ("+15551230000\n", "+15551230000"), ("  +15551230000\r\n", "+15551230000"),
                      ("+1\u{00A0}555\u{00A0}123\u{00A0}0000", "+15551230000"),
                      ("+1\u{2011}555\u{2011}123\u{2011}0000", "+15551230000"),
                      ("\u{202A}+1 555 123 0000\u{202C}", "+15551230000"),
                      ("\u{FEFF}+1 555 123 0000\u{200B}", "+15551230000")])
    func aNumberInInternationalFormat_isCleaned(raw: String, expected: String) {
        #expect(PhoneEnrollmentMachine.normalized(raw) == expected)
    }

    @Test(arguments: ["", "5551230000", "+", "+0555123000", "+1234", "+1555123000012345", "+1 555 abc 0000", "call me",
                      "++15551230000", "+15551230000+", "+1555123000a", "\u{FF0B}15551230000",
                      "+\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}\u{0667}\u{0668}", "+1 555 123 0000 ext 5",
                      "\u{202A}5551230000\u{202C}", "\n"])
    func aNumberThatCantWork_isRefused(raw: String) {
        #expect(PhoneEnrollmentMachine.normalized(raw) == nil)
    }

    @Test func aValidNumber_isSent_andTheScreenWaits() {
        let (state, effects) = run([.submit("+1 555 123 0000")])

        #expect(state.phase == .sending)
        #expect(state.number == "+15551230000")
        #expect(effects == [.send(number: "+15551230000", way: .text, epoch: 1)])
    }

    @Test func aSendThatFinishesAfterTheScreenWasLeft_startsNoCodeStep() {
        let (state, effects) = run([.submit("+15551230000"), .deactivate, .sent(canResend: true, epoch: 1)])

        #expect(state.phase == .sending)
        #expect(effects == [.send(number: "+15551230000", way: .text, epoch: 1)],
                "only the send: no code step was started")
    }

    @Test func anInvalidNumber_isRefusedHere_withNothingSent() {
        let (state, effects) = run([.submit("12")])

        #expect(state.phase == .entering)
        #expect(state.problem == .invalidNumber)
        #expect(effects.isEmpty)
    }

    @Test func aSecondSubmitWhileSending_isIgnored() {
        let (state, effects) = run([.submit("+15551230000"), .submit("+15559990000")])

        #expect(state.number == "+15551230000")
        #expect(effects.count == 1)
    }

    // MARK: The answer

    @Test func whenTheCodeIsSent_theCodeStepStarts_withTheNumberAndWhetherToResend() {
        let (state, effects) = run([.submit("+15551230000"), .sent(canResend: true, epoch: 1)])

        #expect(state.phase == .codeStage)
        #expect(effects.last == .startCode(number: "+15551230000", way: .text, canResend: true))
    }

    @Test func aNumberTheServerRefuses_comesBackToTheField_withTheReason_andAnotherCanBeTried() {
        let (refused, _) = run([.submit("+15550000000"), .rejected(.invalidNumber, epoch: 1)])
        #expect(refused.phase == .entering)
        #expect(refused.problem == .invalidNumber)

        let (again, effects) = run([.submit("+15551230000")], from: refused)
        #expect(again.problem == nil, "the reason goes when the user tries again")
        #expect(effects == [.send(number: "+15551230000", way: .text, epoch: 2)])
    }

    @Test func tooManyMessages_staysOnTheField_withItsOwnReason() {
        let (state, _) = run([.submit("+15551230000"), .rejected(.tooManyRequests, epoch: 1)])

        #expect(state.phase == .entering)
        #expect(state.problem == .tooManyRequests)
    }

    @Test func aDroppedConnection_keepsTheNumber_andTheSameStepCanBeRetried() {
        let (dropped, _) = run([.submit("+15551230000"), .failed(.network, epoch: 1)])
        #expect(dropped.phase == .entering)
        #expect(dropped.requestError == .network)
        #expect(dropped.problem == nil)

        let (retry, effects) = run([.submit("+15551230000")], from: dropped)
        #expect(retry.requestError == nil, "cleared when the next request starts")
        #expect(effects == [.send(number: "+15551230000", way: .text, epoch: 2)])
    }

    /// The server's own limit (`too_many_attempts`) ends the sign-in: another try would find no session. The limit it
    /// lets the user wait out arrives as a rejection, not as this failure.
    @Test func theServersTerminalLimit_endsTheFactor_insteadOfInvitingAnotherTry() {
        let (state, effects) = run([.submit("+15551230000"), .failed(.tooManyAttempts, epoch: 1)])

        #expect(state.phase == .finished)
        #expect(effects.last == .fail(.tooManyAttempts))
    }

    @Test func aLimitTheUserCanWaitOut_staysOnTheNumberStep() {
        let (state, _) = run([.submit("+15551230000"), .rejected(.tooManyRequests, epoch: 1)])

        #expect(state.phase == .entering)
        #expect(state.problem == .tooManyRequests)
    }

    @Test(arguments: [MfaError.tokenInvalid, .rejected, .unexpected(nil), .tokenExpired])
    func anythingElse_endsTheFactor(error: MfaError) {
        let (state, effects) = run([.submit("+15551230000"), .failed(error, epoch: 1)])

        #expect(state.phase == .finished)
        #expect(effects.last == .fail(error))
    }

    @Test func anAnswerAboutAnEarlierNumber_isDropped() {
        let (state, effects) = run([.submit("+15551230000"), .failed(.network, epoch: 1), .submit("+15559990000"),
                                    .sent(canResend: true, epoch: 1)])

        #expect(state.phase == .sending, "the second number is still being sent")
        #expect(!effects.contains { if case .startCode = $0 { true } else { false } })
    }

    @Test func afterDeactivate_nothingMoreIsSent() {
        let (state, effects) = run([.deactivate, .submit("+15551230000")])

        #expect(state.phase == .entering)
        #expect(effects.isEmpty)
    }
}
