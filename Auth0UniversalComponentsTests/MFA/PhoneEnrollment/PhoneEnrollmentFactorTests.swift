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

    @Test func aRequestInFlight_lockstheSheet_onTheWayStepToo() {
        #expect(sut.isBusy(PhoneEnrollmentWayModel(isSending: true)))
        #expect(!sut.isBusy(PhoneEnrollmentWayModel(isSending: false)))
        #expect(!sut.isBusy(PhoneEnrollmentWayModel(requestError: .network)), "a failed send is no request in flight")
    }

    @Test func itHasAScreenForEachStep_andNoneForAnotherFactorsModel() {
        #expect(sut.standardView(for: PhoneEnrollmentModel(), messages: .default) != nil)
        #expect(sut.standardView(for: PhoneEnrollmentWayModel(), messages: .default) != nil)
        #expect(sut.standardView(for: PhoneCodeChallengeModel(destination: "+1"), messages: .default) != nil)
        #expect(sut.standardView(for: ScriptedModel(name: "x", switchFactor: .none, cancel: .none),
                                 messages: .default) == nil)
    }

    // MARK: What the offer says about the ways

    private func offer(ways: [PhoneEnrollmentWay]) -> MfaFactorOffer {
        MfaFactorOffer(id: "phoneEnrollment:0", factor: .phoneEnrollment, label: nil,
                       info: PhoneEnrollmentWay.offerInfo(for: ways))
    }

    @Test(arguments: [
        ([PhoneEnrollmentWay.text], "Get a code by text message"),
        ([.voice], "Get a code by phone call"),
        ([.text, .voice], "Get a code by text message or call")
    ])
    func itsRow_saysHowTheCodeCanComeForThisPhone(ways: [PhoneEnrollmentWay], line: String) {
        let row = sut.row(for: offer(ways: ways), messages: .default)

        #expect(row.title == "Phone")
        #expect(row.subtitle == line)
    }

    @Test func theSessionItMakes_asksOnlyWhenTheOfferListedMoreThanOneWay() async {
        let host = FakeHost()
        let environment = MfaFactorEnvironment(clock: RecordingMfaClock())

        let both = sut.makeSession(for: offer(ways: [.text, .voice]), host: host, environment: environment)
        both.start()
        let numberOnly = sut.makeSession(for: offer(ways: [.text]), host: host, environment: environment)
        numberOnly.start()

        (both.model as? PhoneEnrollmentModel)?.submit("+15551230000")
        (numberOnly.model as? PhoneEnrollmentModel)?.submit("+15551230000")
        await eventually { both.model is PhoneEnrollmentWayModel }

        #expect(both.model is PhoneEnrollmentWayModel)
        #expect(!(numberOnly.model is PhoneEnrollmentWayModel))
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

    @Test func theWaySheet_hasItsWords() {
        #expect(words.way.title == "Choose how to get your code")
        #expect(words.way.subtitle("+15551230000") == "We’ll send a code to +15551230000")
        #expect(words.way.edit == "Edit")
        #expect(words.way.question == "How do you want to receive the code?")
        #expect(words.way.send == "Continue")
        #expect(words.way.close == words.number.close)
        #expect(words.way.noConnection == words.number.noConnection)
        #expect(words.way.tooManyRequests == words.number.tooManyRequests, "one limit, whichever step says it")
    }

    @Test func eachWay_isNamedOnItsChoice() {
        #expect(words.way.choiceTitle(for: .text) == "Text message")
        #expect(words.way.choiceTitle(for: .voice) == "Voice call")
        #expect(words.way.choiceTitle(for: .text) != words.way.choiceTitle(for: .voice))
    }

    @Test func everyWayWord_isAWord_notAKey() {
        let all = [words.way.title, words.way.edit, words.way.question, words.way.textMessage, words.way.voiceCall,
                   words.way.close, words.way.send, words.way.noConnection, words.way.tooManyRequests,
                   words.rowDescriptionCall,
                   words.rowDescriptionTextOrCall, words.number.subtitleCall, words.number.subtitleTextOrCall,
                   words.code.voice.invalidCode, words.code.voice.expiredCode, words.code.voice.resend]
        for word in all { #expect(!word.hasPrefix("mfa.phoneEnrollment"), "\(word) is a key, not a word") }
    }

    @Test func aCalledCode_hasItsOwnWords_andNoneSaysTextOrSms() {
        let called = words.code
        #expect(called.voice.subtitle("+15551230000") == "We called +15551230000 with a code.")
        #expect(called.voice.resend == "Call me again")
        #expect(called.voice.resendCooldown(28) == "Call me again in 28 sec")
        let spoken = [called.voice.subtitle("+1"), called.voice.invalidCode, called.voice.expiredCode,
                      called.voice.resend, called.voice.resendCooldown(5)]
        for word in spoken {
            #expect(!word.localizedCaseInsensitiveContains("text"), "\(word) would be wrong for a call")
            #expect(!word.localizedCaseInsensitiveContains("sms"), "\(word) would be wrong for a call")
            #expect(!word.localizedCaseInsensitiveContains("message"), "\(word) would be wrong for a call")
        }
    }

    @Test func theCodeSheet_wordsItselfByHowTheCodeWent() {
        let code = words.code

        #expect(code.subtitle(number: "+1", way: .text) == code.subtitle("+1"))
        #expect(code.subtitle(number: "+1", way: .voice) == code.voice.subtitle("+1"))
        #expect(code.invalidCode(for: .text) == code.invalidCode)
        #expect(code.invalidCode(for: .voice) == code.voice.invalidCode)
        #expect(code.expiredCode(for: .text) == code.expiredCode)
        #expect(code.expiredCode(for: .voice) == code.voice.expiredCode)
        #expect(code.resend(for: .text) == code.resend)
        #expect(code.resend(for: .voice) == code.voice.resend)
        #expect(code.resendCooldown(for: .text)(9) == code.resendCooldown(9))
        #expect(code.resendCooldown(for: .voice)(9) == code.voice.resendCooldown(9))
    }

    @Test func theTextWords_areTheOnesAppsAlreadyCouldReplace_andStayAsTheyWere() {
        #expect(words.code.subtitle("+1") == "We sent a code to +1.")
        #expect(words.code.resend == "Resend code")
        #expect(words.code.invalidCode == "That code isn't right. Check the message and try again.")
    }

    @Test(arguments: [
        ([PhoneEnrollmentWay.text], "We will send you a verification code through SMS."),
        ([PhoneEnrollmentWay.voice], "We will call you with a verification code."),
        ([PhoneEnrollmentWay.voice, .text], "We will send you a verification code by text message or call."),
        ([], "We will send you a verification code through SMS.")
    ])
    func theNumberSheet_saysHowTheCodeWillCome(ways: [PhoneEnrollmentWay], line: String) {
        #expect(words.numberSubtitle(for: ways) == line)
    }

    @Test func aRowLine_forNoWayAtAll_isTheTextOne() {
        #expect(words.rowDescription(for: []) == words.row.description)
    }

    @Test func anAppCanChangeTheWayWords_andTheVoiceOnes() {
        let edited = MfaMessages.default.with {
            $0.phoneEnrollment.way.voiceCall = "Phone call"
            $0.phoneEnrollment.code.voice.resend = "Ring me again"
            $0.phoneEnrollment.rowDescriptionCall = "Get a call"
        }

        #expect(edited.phoneEnrollment.way.choiceTitle(for: .voice) == "Phone call")
        #expect(edited.phoneEnrollment.way.choiceTitle(for: .text) == "Text message")
        #expect(edited.phoneEnrollment.code.resend(for: .voice) == "Ring me again")
        #expect(edited.phoneEnrollment.code.resend(for: .text) == "Resend code")
        #expect(edited.phoneEnrollment.rowDescription(for: [.voice]) == "Get a call")
    }

    @Test func anAppCanChangeAWord() {
        let edited = MfaMessages.default.with { $0.phoneEnrollment.number.title = "Your mobile number" }

        #expect(edited.phoneEnrollment.number.title == "Your mobile number")
        #expect(edited.phoneEnrollment.number.send == words.number.send)
    }
}
