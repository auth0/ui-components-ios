@testable import Auth0UniversalComponents
import Foundation
import SwiftUI
import Testing

@Suite
struct SignupFormDraftTests {

    private let unitedStates = CountryStore.loadCountries().first { $0.name == "United States" }
    private let goodEmail = "sarah.doe@example.com"
    private let goodNumber = "(423)353-0900"
    private let goodE164 = "+14233530900"

    private func draft(_ fields: [SignupFormField], email: String = "", number: String = "") -> SignupFormDraft {
        SignupFormDraft(fields: fields, email: email, number: number, country: unitedStates)
    }

    private let bothRequired = [SignupFormField(kind: .email, isRequired: true),
                                SignupFormField(kind: .phone, isRequired: true)]
    private let phoneOptional = [SignupFormField(kind: .email, isRequired: true),
                                 SignupFormField(kind: .phone, isRequired: false)]
    private let emailOptional = [SignupFormField(kind: .phone, isRequired: true),
                                 SignupFormField(kind: .email, isRequired: false)]

    // MARK: Words

    @Test func labels_markRequiredAndOptional() {
        #expect(SignupFormField(kind: .email, isRequired: true).label == "Email*")
        #expect(SignupFormField(kind: .phone, isRequired: false).label == "Phone number (Optional)")
        #expect(SignupFormField(kind: .email, isRequired: true, isLocked: true).label == "Email")
    }

    @Test func voiceOverLabels_sayRequiredOptionalOrVerified() {
        #expect(SignupFormField(kind: .email, isRequired: true).accessibilityLabel == "Email, required")
        #expect(SignupFormField(kind: .phone, isRequired: false).accessibilityLabel == "Phone number, optional")
        #expect(SignupFormField(kind: .email, isRequired: true, isLocked: true).accessibilityLabel
                == "Email, verified")
    }

    // MARK: Continue

    @Test func bothRequired_continueNeedsBoth() {
        #expect(!draft(bothRequired).canContinue)
        #expect(!draft(bothRequired, email: goodEmail).canContinue)
        #expect(!draft(bothRequired, number: goodNumber).canContinue)
        #expect(draft(bothRequired, email: goodEmail, number: goodNumber).canContinue)
    }

    @Test func aRequiredFieldHoldingARottenValue_keepsContinueOff() {
        #expect(!draft(bothRequired, email: "not an email", number: goodNumber).canContinue)
        #expect(!draft(bothRequired, email: goodEmail, number: "(423)353").canContinue)
    }

    @Test func anOptionalField_canBeEmptyButNotWrong() {
        #expect(draft(phoneOptional, email: goodEmail).canContinue)
        #expect(draft(phoneOptional, email: goodEmail, number: goodNumber).canContinue)
        #expect(!draft(phoneOptional, email: goodEmail, number: "(423)353").canContinue)
        #expect(!draft(phoneOptional).canContinue)
    }

    @Test func continueValues_followTheFieldsOrder_andDropAnEmptyOptional() {
        let both = draft(bothRequired, email: " \(goodEmail) ", number: goodNumber).continueValues
        #expect(both == [SignupIdentifierValue(kind: .email, value: goodEmail),
                         SignupIdentifierValue(kind: .phone, value: goodE164)])
        #expect(draft(phoneOptional, email: goodEmail).continueValues
                == [SignupIdentifierValue(kind: .email, value: goodEmail)])
        #expect(draft(phoneOptional, email: goodEmail, number: goodNumber).continueValues
                == [SignupIdentifierValue(kind: .email, value: goodEmail),
                    SignupIdentifierValue(kind: .phone, value: goodE164)])
        // The order of the array it is given, phone first.
        #expect(draft(emailOptional, email: goodEmail, number: goodNumber).continueValues.map(\.kind)
                == [.phone, .email])
    }

    // MARK: Skip for now

    @Test func skip_isOnlyOfferedWithAnOptionalField() {
        #expect(!draft(bothRequired).hasOptionalField)
        #expect(!draft(bothRequired, email: goodEmail, number: goodNumber).canSkip)
        #expect(draft(phoneOptional).hasOptionalField)
        #expect(draft(emailOptional).hasOptionalField)
    }

    @Test func skip_needsEveryRequiredFieldGood() {
        #expect(!draft(phoneOptional).canSkip)
        #expect(!draft(phoneOptional, email: "nope").canSkip)
        #expect(draft(phoneOptional, email: goodEmail).canSkip)
        #expect(!draft(emailOptional, email: goodEmail).canSkip)
        #expect(draft(emailOptional, number: goodNumber).canSkip)
    }

    @Test func skip_ignoresWhatTheOptionalFieldHolds_andReturnsOnlyRequiredValues() {
        let filled = draft(phoneOptional, email: goodEmail, number: goodNumber)
        #expect(filled.canSkip)
        #expect(filled.skipValues == [SignupIdentifierValue(kind: .email, value: goodEmail)])
        // Skipping drops a half-typed optional number too.
        let half = draft(phoneOptional, email: goodEmail, number: "(423)353")
        #expect(half.canSkip)
        #expect(half.skipValues == [SignupIdentifierValue(kind: .email, value: goodEmail)])
    }

    // MARK: A verified field

    @Test func aLockedField_holdsItsValue_andCountsAsFilled() {
        let fields = [SignupFormField(kind: .email, isRequired: true, initialValue: goodEmail, isLocked: true),
                      SignupFormField(kind: .phone, isRequired: true)]
        #expect(!draft(fields).canContinue)
        // What was typed in the locked field doesn't matter: its own value stands.
        let filled = draft(fields, email: "other@example.com", number: goodNumber)
        #expect(filled.canContinue)
        #expect(filled.continueValues == [SignupIdentifierValue(kind: .email, value: goodEmail),
                                          SignupIdentifierValue(kind: .phone, value: goodE164)])
        #expect(draft(fields).firstIncompleteField?.kind == .phone)
    }

    @Test func aLockedRequiredField_isKeptOnSkip() {
        let fields = [SignupFormField(kind: .email, isRequired: true, initialValue: goodEmail, isLocked: true),
                      SignupFormField(kind: .phone, isRequired: false)]
        let result = draft(fields)
        #expect(result.canSkip)
        #expect(result.skipValues == [SignupIdentifierValue(kind: .email, value: goodEmail)])
    }

    // MARK: Focus and messages

    @Test func firstIncompleteField_skipsAnEmptyOptionalOne() {
        #expect(draft(bothRequired).firstIncompleteField?.kind == .email)
        #expect(draft(phoneOptional, email: goodEmail).firstIncompleteField == nil)
        #expect(draft(phoneOptional, email: goodEmail, number: "(423)353").firstIncompleteField?.kind == .phone)
    }

    @Test func validationMessage_isOnlyForTypedValuesThatAreWrong() {
        let result = draft(bothRequired, email: "nope", number: "")
        #expect(result.validationMessage(for: bothRequired[0]) == "Please enter a valid email address.")
        #expect(result.validationMessage(for: bothRequired[1]) == nil)
        #expect(draft(bothRequired, number: "(423)353").validationMessage(for: bothRequired[1])
                == "Please enter a valid phone number.")
    }

    // MARK: What is typed

    @Test func aPhoneTypedWithItsOwnCountryCode_winsOverThePickedCountry() {
        let result = draft(bothRequired, email: goodEmail, number: "+44 7700 900123")
        #expect(result.canContinue)
        #expect(result.continueValues.last == SignupIdentifierValue(kind: .phone, value: "+447700900123"))
    }

    @Test func anEmail_isTrimmedOfNewlinesAndNonBreakingSpaces() {
        let newline = draft(bothRequired, email: "\(goodEmail)\n", number: goodNumber)
        #expect(newline.canContinue)
        #expect(newline.continueValues.first == SignupIdentifierValue(kind: .email, value: goodEmail))
        let nonBreaking = draft(bothRequired, email: "\u{00A0}\(goodEmail)\u{00A0}", number: goodNumber)
        #expect(nonBreaking.canContinue)
        #expect(nonBreaking.continueValues.first == SignupIdentifierValue(kind: .email, value: goodEmail))
    }

    @Test func aPhoneInAnotherScript_countsAsDigits_butOtherNumeralsDoNot() {
        let arabicIndic = draft(bothRequired, email: goodEmail, number: "٤٢٣٣٥٣٠٩٠٠")
        #expect(arabicIndic.continueValues.last == SignupIdentifierValue(kind: .phone, value: goodE164))
        let fraction = draft(bothRequired, email: goodEmail, number: "(423)353-090½")
        #expect(!fraction.canContinue)
        #expect(fraction.validationMessage(for: bothRequired[1]) == "Please enter a valid phone number.")
    }

    @Test func withoutACountry_aTypedPhoneIsNotGood_andAnEmptyOptionalOneStillIs() {
        func noCountry(_ fields: [SignupFormField], number: String) -> SignupFormDraft {
            SignupFormDraft(fields: fields, email: goodEmail, number: number, country: nil)
        }
        #expect(!noCountry(bothRequired, number: goodNumber).canContinue)
        #expect(!noCountry(phoneOptional, number: goodNumber).canContinue)
        #expect(noCountry(phoneOptional, number: "").canContinue)
        #expect(noCountry(phoneOptional, number: "").continueValues
                == [SignupIdentifierValue(kind: .email, value: goodEmail)])
    }

    @Test func aLockedOptionalField_isNotSkippable_andHasNoSkipHint() {
        let fields = [SignupFormField(kind: .email, isRequired: true),
                      SignupFormField(kind: .phone, isRequired: false, initialValue: goodE164, isLocked: true)]
        let result = draft(fields, email: goodEmail)
        #expect(!result.hasOptionalField)
        #expect(!result.canSkip)
        #expect(result.skipHint == nil)
        #expect(result.canContinue)
    }

    // MARK: Return key and focus

    @Test func returnKey_isNextUntilTheLastEditableField() {
        #expect(draft(bothRequired).returnKey(for: bothRequired[0]) == .next)
        #expect(draft(bothRequired).returnKey(for: bothRequired[1]) == .continue)
        #expect(draft(bothRequired).nextEditableField(after: bothRequired[0])?.kind == .phone)
        #expect(draft(bothRequired).nextEditableField(after: bothRequired[1]) == nil)
        #expect(SignupFormDraft.ReturnKey.next.title == "Next")
        #expect(SignupFormDraft.ReturnKey.continue.title == "Continue")
    }

    @Test func returnKey_passesOverAVerifiedFieldAfterIt() {
        let fields = [SignupFormField(kind: .phone, isRequired: true),
                      SignupFormField(kind: .email, isRequired: true, initialValue: goodEmail, isLocked: true)]
        #expect(draft(fields).nextEditableField(after: fields[0]) == nil)
        #expect(draft(fields).returnKey(for: fields[0]) == .continue)
    }

    @Test func focus_goesToTheFieldWithAnError_first() {
        let result = draft(bothRequired, email: "nope", number: goodNumber)
        #expect(result.fieldToFocus()?.kind == .email)
        // A valid value the server rejected is still where the user has to work.
        let rejected = draft(bothRequired, email: goodEmail, number: goodNumber)
        #expect(rejected.fieldToFocus()?.kind == .email)
        #expect(rejected.fieldToFocus(withErrorOn: [.phone])?.kind == .phone)
    }

    @Test func focus_goesToTheFirstFieldToFill_thenTheFirstEditableOne() {
        #expect(draft(bothRequired, email: goodEmail).fieldToFocus()?.kind == .phone)
        // Back from Edit: everything is good, so the first field that can be edited.
        #expect(draft(phoneOptional, email: goodEmail, number: goodNumber).fieldToFocus()?.kind == .email)
        let verified = [SignupFormField(kind: .email, isRequired: true, initialValue: goodEmail, isLocked: true),
                        SignupFormField(kind: .phone, isRequired: true, initialValue: goodE164)]
        #expect(draft(verified, number: goodNumber).fieldToFocus()?.kind == .phone)
        // Never a verified field, even when it is said to have the error.
        #expect(draft(verified, number: goodNumber).fieldToFocus(withErrorOn: [.email])?.kind == .phone)
    }

    // MARK: Words for VoiceOver

    @Test func skipHint_namesTheFieldThatIsLeftOut() {
        #expect(draft(phoneOptional).skipHint == "Continues without the phone number")
        #expect(draft(emailOptional).skipHint == "Continues without the email")
        #expect(draft(bothRequired).skipHint == nil)
    }

    @Test func newErrors_areOnlyTheOnesNotShownBefore() {
        #expect(SignupFormDraft.addedMessages(from: [], to: ["A"]) == ["A"])
        #expect(SignupFormDraft.addedMessages(from: ["A"], to: ["A", "B"]) == ["B"])
        #expect(SignupFormDraft.addedMessages(from: ["A", "B"], to: ["B"]).isEmpty)
    }

    @Test func aFieldsValue_saysItIsInvalidWhileAnErrorShows() {
        #expect(LoginFieldErrors.accessibilityValue(text: "nope", error: nil) == "nope")
        #expect(LoginFieldErrors.accessibilityValue(text: "nope", error: "Please enter a valid email address.")
                == "nope, invalid, Please enter a valid email address.")
        #expect(LoginFieldErrors.accessibilityValue(text: "", error: "Required") == "invalid, Required")
    }

    // MARK: Skip for now on the screens

    @Test func skipButton_carriesItsHint() {
        #expect(LoginSkipButton(hint: "Continues without the phone number") {}.hint
                == "Continues without the phone number")
        #expect(LoginSkipButton {}.hint == nil)
    }

    @Test func codeScreen_passesItsSkipWordsOn_andDefaultsToNone() {
        let skipping = LoginCodeScreen(onVerify: { _ in }, skipTitle: "Skip for now", onSkip: {},
                                       skipHint: "Creates your account without verifying your phone number")
        #expect(skipping.skipTitle == "Skip for now")
        #expect(skipping.onSkip != nil)
        #expect(skipping.skipHint == "Creates your account without verifying your phone number")
        let plain = LoginCodeScreen(onVerify: { _ in })
        #expect(plain.skipTitle == nil)
        #expect(plain.onSkip == nil)
        #expect(plain.skipHint == nil)
    }
}
