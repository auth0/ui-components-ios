import Testing
@testable import Auth0UniversalComponents

@Suite struct SignupFormTests {

    private let email = SignupIdentifierValue(kind: .email, value: "sarah.doe@example.com")
    private let phone = SignupIdentifierValue(kind: .phone, value: "+15551234567")
    private let blankPhone = SignupIdentifierValue(kind: .phone, value: "")
    private let blankEmail = SignupIdentifierValue(kind: .email, value: "  ")

    private let bothRequired = SignupRoles(required: [.email, .phone])
    private let phoneOptional = SignupRoles(required: [.email], optional: [.phone])
    private let emailOptional = SignupRoles(required: [.phone], optional: [.email])

    // MARK: queue

    @Test func bothRequired_goEmailFirst_whateverTheOrderTheyWereGivenIn() {
        #expect(SignupForm.queue([phone, email], roles: bothRequired) == [email, phone])
        #expect(SignupForm.queue([email, phone], roles: bothRequired) == [email, phone])
    }

    @Test func aRequiredOne_goesBeforeAnOptionalOne() {
        #expect(SignupForm.queue([phone, email], roles: phoneOptional) == [email, phone])
    }

    @Test func anOptionalEmail_withARequiredPhone_putsThePhoneFirst() {
        #expect(SignupForm.queue([email, phone], roles: emailOptional) == [phone, email])
    }

    @Test func anEmptyOptionalValue_isDropped() {
        #expect(SignupForm.queue([email, blankPhone], roles: phoneOptional) == [email])
        #expect(SignupForm.queue([blankEmail, phone], roles: emailOptional) == [phone])
    }

    @Test func aRequiredValue_isKeptAsItIs() {
        #expect(SignupForm.queue([email, blankPhone], roles: bothRequired) == [email, blankPhone])
    }

    @Test func aKindTheSignupDoesNotAskFor_isDropped() {
        #expect(SignupForm.queue([email, phone], roles: SignupRoles(required: [.email])) == [email])
    }

    @Test func aKindGivenTwice_keepsTheFirst() {
        let other = SignupIdentifierValue(kind: .email, value: "other@example.com")
        #expect(SignupForm.queue([email, other, phone], roles: bothRequired) == [email, phone])
        #expect(SignupForm.queue([other, email, phone], roles: bothRequired) == [other, phone])
    }

    @Test func aMissingOptionalKind_isJustNotThere() {
        #expect(SignupForm.queue([email], roles: phoneOptional) == [email])
    }

    // MARK: changes

    private let editedEmail = SignupIdentifierValue(kind: .email, value: "sarah@example.com")
    private let editedPhone = SignupIdentifierValue(kind: .phone, value: "+15557654321")

    @Test func aValueThatDidNotChange_isNotSentAgain() {
        #expect(SignupForm.changes(from: [email], to: [email, phone], verified: []) == [phone])
        #expect(SignupForm.changes(from: [email], to: [email], verified: []).isEmpty)
    }

    @Test func aValueThatChanged_isSentAgain() {
        #expect(SignupForm.changes(from: [email], to: [editedEmail], verified: []) == [editedEmail])
    }

    @Test func aVerifiedKind_isNeverSentAgain() {
        #expect(SignupForm.changes(from: [email], to: [editedEmail], verified: [.email]).isEmpty)
        #expect(SignupForm.changes(from: [email, phone], to: [editedEmail, editedPhone], verified: [.email])
                == [editedPhone])
    }

    @Test func nothingChanged_givesNothing() {
        #expect(SignupForm.changes(from: [email, phone], to: [email, phone], verified: []).isEmpty)
        #expect(SignupForm.changes(from: [], to: [], verified: []).isEmpty)
    }

    @Test func aChangeOfOnlyWhitespace_isNotAChange() {
        let padded = SignupIdentifierValue(kind: .email, value: " \(email.value) ")
        #expect(SignupForm.changes(from: [email], to: [padded], verified: []).isEmpty)
    }

    @Test func anEmailThatOnlyDiffersInCase_isNotAChange() {
        let shouted = SignupIdentifierValue(kind: .email, value: " Sarah.Doe@Example.com ")
        #expect(SignupForm.changes(from: [email], to: [shouted], verified: []).isEmpty)
    }

    @Test func aPhoneIsComparedAsItIs() {
        let sent = SignupIdentifierValue(kind: .phone, value: "+15551234567")
        let padded = SignupIdentifierValue(kind: .phone, value: " +15551234567 ")
        let other = SignupIdentifierValue(kind: .phone, value: "+15551234568")
        #expect(SignupForm.changes(from: [sent], to: [padded], verified: []).isEmpty)
        #expect(SignupForm.changes(from: [sent], to: [other], verified: []) == [other])
    }

    @Test func aClearedValue_hasNothingToSend() {
        #expect(SignupForm.changes(from: [email, phone], to: [email, blankPhone], verified: []).isEmpty)
    }

    @Test func theChangesKeepTheOrderOfTheValues() {
        #expect(SignupForm.changes(from: [], to: [phone, email], verified: []) == [phone, email])
    }
}
