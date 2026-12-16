@testable import Auth0UniversalComponents
import Foundation
import Testing

@MainActor
final class ScriptedEnrollmentTransport: PhoneEnrollmentTransport {
    var sends: [Result<PhoneEnrollmentSend, MfaError>]
    var verifies: [Result<PhoneEnrollmentVerification, MfaError>]
    private(set) var log: [String] = []

    init(send: [Result<PhoneEnrollmentSend, MfaError>] = [],
         verify: [Result<PhoneEnrollmentVerification, MfaError>] = []) {
        sends = send
        verifies = verify
    }

    func sendCode(to number: String, while isWanted: () -> Bool) async throws -> PhoneEnrollmentSend {
        log.append("send \(number)")
        return try (sends.isEmpty ? .success(.sent(canResend: true)) : sends.removeFirst()).get()
    }

    func verify(code: String, while isWanted: () -> Bool) async throws -> PhoneEnrollmentVerification {
        log.append("verify \(code)")
        return try (verifies.isEmpty ? .success(.verified) : verifies.removeFirst()).get()
    }
}

/// Setting up a phone on its own, with a fake Core around it.
@Suite
@MainActor
struct PhoneEnrollmentSessionTests {

    private let clock = RecordingMfaClock()
    private let host = FakeHost()

    private func session(_ transport: ScriptedEnrollmentTransport, cooldown: Int = 0) -> PhoneEnrollmentSession {
        clock.suspends = true
        host.canSwitch = true
        return PhoneEnrollmentSession(factor: .phoneEnrollment, transport: transport,
                                      policy: PhoneEnrollmentPolicy(resendCooldownSeconds: cooldown), clock: clock,
                                      host: host)
    }

    private func number(_ session: PhoneEnrollmentSession) -> PhoneEnrollmentModel? {
        session.model as? PhoneEnrollmentModel
    }

    private func code(_ session: PhoneEnrollmentSession) -> PhoneCodeChallengeModel? {
        session.model as? PhoneCodeChallengeModel
    }

    private func reachTheCode(_ transport: ScriptedEnrollmentTransport) async -> PhoneEnrollmentSession {
        let sut = session(transport)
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
        await settle()

        #expect(host.events.isEmpty, "nothing reaches the Core after the flow is over")
    }
}
