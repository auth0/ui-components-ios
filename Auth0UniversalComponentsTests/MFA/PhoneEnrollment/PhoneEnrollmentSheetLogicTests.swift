@testable import Auth0UniversalComponents
import Testing

/// The decisions behind the two sheets, tested without drawing them.
@Suite
struct PhoneEnrollmentSheetLogicTests {

    private let copy = MfaMessages.default.phoneEnrollment.code

    // MARK: What the code sheet says is wrong

    private func problem(_ model: PhoneCodeChallengeModel,
                         isRejectionHidden: Bool = false) -> PhoneEnrollmentCodeProblem? {
        PhoneEnrollmentCodeProblem(for: model, isRejectionHidden: isRejectionHidden)
    }

    @Test func nothingWrong_saysNothing() {
        #expect(problem(PhoneCodeChallengeModel(destination: "+1")) == nil)
    }

    @Test func aLostConnection_comesFirst_overEverythingElse() {
        let model = PhoneCodeChallengeModel(destination: "+1", isCodeRejected: true, isCodeExpired: true,
                                            requestError: .network)

        #expect(problem(model) == .noConnection)
    }

    @Test func aRefusedNewCode_comesBeforeAnExpiredOrWrongCode() {
        let model = PhoneCodeChallengeModel(destination: "+1", isCodeRejected: true, isCodeExpired: true,
                                            requestError: .tooManyAttempts)

        #expect(problem(model) == .tooManyRequests)
    }

    @Test func anExpiredCode_comesBeforeAWrongOne() {
        let model = PhoneCodeChallengeModel(destination: "+1", isCodeRejected: true, isCodeExpired: true)

        #expect(problem(model) == .expiredCode)
    }

    @Test func aWrongCode_isShown_untilTheUserRetypes() {
        let model = PhoneCodeChallengeModel(destination: "+1", isCodeRejected: true)

        #expect(problem(model) == .invalidCode)
        #expect(problem(model, isRejectionHidden: true) == nil)
    }

    @Test func retypingHidesOnlyTheRejection_notTheOthers() {
        let expired = PhoneCodeChallengeModel(destination: "+1", isCodeExpired: true)
        let offline = PhoneCodeChallengeModel(destination: "+1", requestError: .network)

        #expect(problem(expired, isRejectionHidden: true) == .expiredCode)
        #expect(problem(offline, isRejectionHidden: true) == .noConnection)
    }

    @Test func anotherKindOfRequestError_isNotOneOfTheSheetsLines() {
        #expect(problem(PhoneCodeChallengeModel(destination: "+1", requestError: .tokenInvalid)) == nil)
    }

    @Test func eachProblem_hasItsOwnWords() {
        #expect(PhoneEnrollmentCodeProblem.noConnection.text(in: copy) == copy.noConnection)
        #expect(PhoneEnrollmentCodeProblem.tooManyRequests.text(in: copy) == copy.tooManyRequests)
        #expect(PhoneEnrollmentCodeProblem.expiredCode.text(in: copy) == copy.expiredCode)
        #expect(PhoneEnrollmentCodeProblem.invalidCode.text(in: copy) == copy.invalidCode)
        let all = [copy.noConnection, copy.tooManyRequests, copy.expiredCode, copy.invalidCode]
        #expect(Set(all).count == 4, "no two problems read the same")
    }

    // MARK: A called code

    @Test func aCalledCode_isWordedForACall_inTheTwoProblemsThatMentionTheCode() {
        #expect(PhoneEnrollmentCodeProblem.invalidCode.text(in: copy, way: .voice) == copy.voice.invalidCode)
        #expect(PhoneEnrollmentCodeProblem.expiredCode.text(in: copy, way: .voice) == copy.voice.expiredCode)
        #expect(PhoneEnrollmentCodeProblem.invalidCode.text(in: copy) == copy.invalidCode, "text unless told otherwise")
    }

    @Test(arguments: [PhoneEnrollmentCodeProblem.noConnection, .tooManyRequests])
    func theProblemsThatDontMentionTheCode_readTheSameForACall(problem: PhoneEnrollmentCodeProblem) {
        #expect(problem.text(in: copy, way: .voice) == problem.text(in: copy, way: .text))
    }

    @Test func theWayOfAPhoneCodeStep_isTheWayThatWasChosen() {
        #expect(PhoneEnrollmentWay(.text) == .text)
        #expect(PhoneEnrollmentWay(.voice) == .voice)
    }

    // MARK: What the way sheet says is wrong

    private let wayCopy = MfaMessages.default.phoneEnrollment.way

    @Test func aLostConnection_isTheWaySheetsOneLine() {
        #expect(PhoneEnrollmentWayModel(requestError: .network).problem(in: wayCopy) == wayCopy.noConnection)
    }

    @Test func aLimit_isTheWaySheetsOtherLine() {
        #expect(PhoneEnrollmentWayModel(problem: .tooManyRequests).problem(in: wayCopy) == wayCopy.tooManyRequests)
    }

    @Test func aLimit_comesBeforeALostConnection() {
        let model = PhoneEnrollmentWayModel(problem: .tooManyRequests, requestError: .network)

        #expect(model.problem(in: wayCopy) == wayCopy.tooManyRequests)
    }

    @Test func aRefusedNumber_isNotOnTheWaySheet() {
        #expect(PhoneEnrollmentWayModel(problem: .invalidNumber).problem(in: wayCopy) == nil)
    }

    @Test(arguments: [nil, MfaError.tooManyAttempts, .tokenInvalid, .rejected])
    func anythingElse_isNotOnTheWaySheet(error: MfaError?) {
        #expect(PhoneEnrollmentWayModel(requestError: error).problem(in: wayCopy) == nil)
    }

    // MARK: What Return does on the number sheet

    @Test func returnWhileSending_isIgnored_andTheNumberIsNotEvenParsed() {
        var parsed = false
        let decision = PhoneEnrollmentNumberSubmit.decide(isSending: true, hasValidationError: false,
                                                          e164: { parsed = true; return "+15551230000" }())

        #expect(decision == .ignore)
        #expect(!parsed)
    }

    @Test func returnWithAnErrorShowing_isIgnored() {
        #expect(PhoneEnrollmentNumberSubmit.decide(isSending: false, hasValidationError: true,
                                                   e164: "+15551230000") == .ignore)
    }

    @Test func aNumberThatIsNotOne_isRefused_withNothingSent() {
        #expect(PhoneEnrollmentNumberSubmit.decide(isSending: false, hasValidationError: false, e164: nil) == .refuse)
    }

    @Test func aGoodNumber_isSent_inInternationalFormat() {
        #expect(PhoneEnrollmentNumberSubmit.decide(isSending: false, hasValidationError: false,
                                                   e164: "+15551230000") == .send("+15551230000"))
    }

    @Test(arguments: [(true, true), (true, false), (false, true)])
    func anyGuard_winsOverAGoodNumber(isSending: Bool, hasValidationError: Bool) {
        #expect(PhoneEnrollmentNumberSubmit.decide(isSending: isSending, hasValidationError: hasValidationError,
                                                   e164: "+15551230000") == .ignore)
    }
}
