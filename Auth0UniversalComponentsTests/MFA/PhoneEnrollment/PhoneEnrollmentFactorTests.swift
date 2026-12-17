@testable import Auth0UniversalComponents
import Foundation
import Testing

@Suite
@MainActor
struct PhoneEnrollmentFactorTests {

    private let sut = PhoneEnrollmentFactor(transport: ScriptedEnrollmentTransport())
    private let offer = MfaFactorOffer(id: "phoneEnrollment:0", factor: .phoneEnrollment, label: nil)

    @Test func itSetsSomethingUp_onASheet_besideTextedCodes() {
        #expect(sut.isEnrollment)
        #expect(sut.presentation == .sheet)
        #expect(sut.id == .phoneEnrollment)
        #expect(sut.rank == PhoneCodeFactor(delivery: .text, transport: ScriptedPhoneCodeTransport()).rank)
    }

    @Test func itsRow_saysPhone_withASetUpWord() {
        let row = sut.row(for: offer, messages: .default)

        #expect(row.title == "Phone")
        #expect(row.subtitle == "Get a code by text message")
        #expect(row.actionTitle == "Set up")
        #expect(row.icon == nil)
        #expect(row.systemImage == "phone", "a handset icon")
    }

    @Test func aRequestInFlight_lockstheSheet_onEitherStep() {
        #expect(sut.isBusy(PhoneEnrollmentModel(isSending: true)))
        #expect(!sut.isBusy(PhoneEnrollmentModel(isSending: false)))
        #expect(sut.isBusy(PhoneCodeChallengeModel(destination: "+1", isVerifying: true)))
        #expect(!sut.isBusy(PhoneCodeChallengeModel(destination: "+1", isVerifying: false)))
        #expect(sut.isBusy(PhoneCodeChallengeModel(destination: "+1", isResending: true)), "a resend locks it too")
        #expect(!sut.isBusy(PhoneCodeChallengeModel(destination: "+1", isResending: false)))
    }

    @Test func itHasAScreenForEachStep_andNoneForAnotherFactorsModel() {
        #expect(sut.standardView(for: PhoneEnrollmentModel(), messages: .default) != nil)
        #expect(sut.standardView(for: PhoneCodeChallengeModel(destination: "+1"), messages: .default) != nil)
        #expect(sut.standardView(for: ScriptedModel(name: "x", switchFactor: .none, cancel: .none),
                                 messages: .default) == nil)
    }

    @Test func theCoreCanRunItLikeAnyFactor() {
        let registry = MfaFactorRegistry([sut])

        #expect(registry.isEnrollment(offer))
        #expect(registry.eligible([offer]) == [offer])
    }

    @Test func aResendInFlight_locksTheSheet_whateverTheCodeAndTheWait() {
        let resending = PhoneCodeChallengeModel(destination: "+1", isResending: true, canResend: false)

        #expect(sut.isBusy(resending))
        #expect(!sut.isBusy(PhoneCodeChallengeModel(destination: "+1", isResending: false, canResend: false)))
    }
}

@Suite
struct PhoneEnrollmentMessagesTests {

    private let words = MfaMessages.default.phoneEnrollment

    @Test func everyWord_isAWord_notAKey() {
        let all = [words.row.title, words.row.description, words.number.title, words.number.subtitle,
                   words.number.close, words.number.send, words.number.invalidNumber, words.number.tooManyRequests,
                   words.number.noConnection, words.code.fieldLabel, words.code.verify, words.code.invalidCode,
                   words.code.expiredCode, words.code.noConnection, words.code.tooManyRequests, words.code.resend]
        for word in all { #expect(!word.hasPrefix("mfa.phoneEnrollment"), "\(word) is a key, not a word") }
    }

    @Test func wordsWithValues_fillThemIn() {
        #expect(words.code.title(6) == "Enter the 6-digit code")
        #expect(words.code.subtitle("+15551230000") == "We sent a code to +15551230000.")
        #expect(words.code.resendCooldown(42) == "Resend in 42 sec")
    }

    @Test func anAppCanChangeAWord() {
        let edited = MfaMessages.default.with { $0.phoneEnrollment.number.title = "Your mobile number" }

        #expect(edited.phoneEnrollment.number.title == "Your mobile number")
        #expect(edited.phoneEnrollment.number.send == words.number.send)
    }
}
