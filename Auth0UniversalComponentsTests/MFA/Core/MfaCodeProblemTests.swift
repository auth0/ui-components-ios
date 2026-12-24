@testable import Auth0UniversalComponents
import Testing

/// What a code step says is wrong, in the order it says it. Every code step shares this, so the sign-in's code and the
/// first code of a new set-up can't word it differently.
@Suite
struct MfaCodeProblemTests {

    private func problem(_ error: MfaError? = nil, rejected: Bool = false, hidden: Bool = false) -> MfaCodeProblem? {
        MfaCodeProblem(requestError: error, isCodeRejected: rejected, isRejectionHidden: hidden)
    }

    @Test func nothingIsWrong_whenNothingCameBack() {
        #expect(problem() == nil)
    }

    @Test func aWrongCode_isSaid() {
        #expect(problem(rejected: true) == .invalidCode)
    }

    @Test func aWrongCode_isHiddenOnceTheUserRetypes() {
        #expect(problem(rejected: true, hidden: true) == nil)
    }

    @Test(arguments: [true, false])
    func aDroppedConnection_isSaid_andRetypingDoesNotHideIt(_ hidden: Bool) {
        #expect(problem(.network, hidden: hidden) == .noConnection)
    }

    @Test func aDroppedConnection_isSaidBeforeAWrongCode() {
        #expect(problem(.network, rejected: true) == .noConnection)
    }

    @Test func otherErrors_areNotSaidHere_becauseTheyEndTheStep() {
        #expect(problem(.tooManyAttempts) == nil)
    }

    @Test func eachCallerPassesItsOwnWords() {
        #expect(MfaCodeProblem.invalidCode.text(noConnection: "offline", invalidCode: "Nope") == "Nope")
        #expect(MfaCodeProblem.noConnection.text(noConnection: "offline", invalidCode: "Nope") == "offline")
    }

    @Test func bothCodeSteps_sayTheSameThingInTheSameWords_byDefault() {
        let signIn = MfaMessages.default.totpChallenge
        let setUp = MfaMessages.default.totpEnrollment
        #expect(signIn.invalidCode == setUp.invalidCode)
        #expect(signIn.noConnection == setUp.noConnection)
    }
}

@Suite
struct MfaCodeDigitsTests {

    @Test func onlyAsciiDigitsStay() {
        #expect(MfaCodeDigits.only("123 456") == "123456")
        #expect(MfaCodeDigits.only("12-34") == "1234")
        #expect(MfaCodeDigits.only("١٢٣٤٥٦") == "", "Arabic-Indic digits can't be sent")
        #expect(MfaCodeDigits.only("") == "")
    }

    @Test func aCodeIsCompleteOnlyWithAllItsDigits() {
        #expect(MfaCodeDigits.isComplete("123456", length: 6))
        #expect(!MfaCodeDigits.isComplete("12345", length: 6))
        #expect(!MfaCodeDigits.isComplete("123 45", length: 6), "six characters, but not six digits")
        #expect(!MfaCodeDigits.isComplete("١٢٣٤٥٦", length: 6))
    }
}
