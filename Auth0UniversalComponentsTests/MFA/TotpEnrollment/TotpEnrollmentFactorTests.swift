@testable import Auth0UniversalComponents
import Foundation
import SwiftUI
import Testing

@MainActor
private struct NoTransport: TotpEnrollmentTransport {
    func start(while isWanted: () -> Bool) async throws -> TotpEnrollmentKey { throw MfaError.unexpected(nil) }
    func confirm(code: String, while isWanted: () -> Bool) async throws -> TotpEnrollmentConfirmation {
        throw MfaError.unexpected(nil)
    }
}

@Suite
@MainActor
struct TotpEnrollmentFactorTests {

    private let sut = TotpEnrollmentFactor(transport: NoTransport())
    private let offer = MfaFactorOffer(id: "totpEnrollment:0", factor: .totpEnrollment, label: nil)

    @Test func itSetsSomethingUp_onASheet_aboveATextedCode() {
        #expect(sut.id == .totpEnrollment)
        #expect(sut.isEnrollment)
        #expect(sut.presentation == .sheet)
        #expect(sut.rank < PhoneCodeFactor(delivery: .text, transport: ScriptedPhoneCodeTransport()).rank)
        #expect(sut.rank > TotpFactor(transport: ScriptedTotpTransport()).rank,
                "after checking a code the user already has")
    }

    @Test func itsSheet_isAsTallAsItsContent_soNothingScrolls() {
        #expect(sut.wantsFittedSheet(TotpEnrollmentModel()))
        #expect(!TotpFactor(transport: ScriptedTotpTransport()).wantsFittedSheet(TotpChallengeModel(canSwitch: true)),
                "other factors keep the half or two-thirds sheet")
    }

    @Test func itsRow_saysAuthenticatorApp_withASetUpWord() {
        let row = sut.row(for: offer, messages: .default)

        #expect(row.title == "Authenticator app")
        #expect(row.actionTitle == "Set up")
        #expect(row.icon == "totp")
    }

    @Test func aRequestInFlight_locksTheSheet_andNothingElseDoes() {
        #expect(sut.isBusy(TotpEnrollmentModel(isBusy: true)))
        #expect(!sut.isBusy(TotpEnrollmentModel(key: nil)))
        #expect(!sut.isBusy(TotpEnrollmentModel(requestError: .network)))
    }

    @Test func itDrawsItsOwnModel_andNoOnesElse() {
        #expect(sut.standardView(for: TotpEnrollmentModel(), messages: .default) != nil)
        #expect(sut.standardView(for: PhoneEnrollmentModel(), messages: .default) == nil)
    }
}

@Suite
struct TotpEnrollmentMessagesTests {

    private let words = MfaMessages.default.totpEnrollment

    @Test func everyWord_isAWord_notAKey() {
        let all = [words.row.title, words.row.description, words.rowAction, words.close, words.continueButton,
                   words.title, words.scanQRSubtitle, words.copyCodeSubtitle, words.setupKey, words.cantScan,
                   words.copyKey, words.copied, words.copyKeyLabel,
                   words.scanInstead, words.tryAgain, words.codeTitle, words.codeSubtitle, words.fieldLabel,
                   words.invalidCode, words.noConnection]
        for word in all { #expect(!word.hasPrefix("mfa.totpEnrollment"), "\(word) is a key, not a word") }
    }

    @Test func theWordsAreTheDesigns() {
        #expect(words.title == "Set up an authenticator app")
        #expect(words.scanQRSubtitle == "Scan this QR code with an authenticator app, like Google Authenticator.")
        #expect(words.copyCodeSubtitle == "Copy this key, paste it into your authenticator app, then tap Continue.")
        #expect(words.setupKey == "Setup key")
        #expect(words.cantScan == "Can't scan the QR code?")
        #expect(words.copyKey == "Copy key")
        #expect(words.scanInstead == "Scan the QR code instead")
        #expect(words.codeTitle == "Enter the 6-digit code")
        #expect(words.codeSubtitle == "Open your authenticator app to see the code.")
        #expect(words.fieldLabel == "One-time code")
        #expect(words.continueButton == "Continue")
    }

    @Test func anAppCanChangeAWord() {
        let edited = MfaMessages.default.with { $0.totpEnrollment.title = "Add your authenticator" }

        #expect(edited.totpEnrollment.title == "Add your authenticator")
        #expect(edited.totpEnrollment.continueButton == words.continueButton)
    }
}
