import Auth0
import Testing
@testable import Auth0UniversalComponents

@Suite struct SignupRolesTests {

    private func roles(_ identifiers: (IdentifierType, Bool)...) -> SignupRoles {
        SignupRoles(identifiers.map { SignupIdentifier(type: $0.0, isRequired: $0.1) })
    }

    @Test func bothRequired_areRead_emailFirst() {
        #expect(roles((.phone, true), (.email, true)) == SignupRoles(required: [.email, .phone], optional: []))
    }

    @Test func oneOptional_isReadAsOptional() {
        #expect(roles((.email, true), (.phone, false)) == SignupRoles(required: [.email], optional: [.phone]))
    }

    @Test func anOptionalEmail_besideARequiredPhone_isRead() {
        #expect(roles((.email, false), (.phone, true)) == SignupRoles(required: [.phone], optional: [.email]))
    }

    @Test func noneRequired_isReadAsAllOptional_andNothingIsInvented() {
        #expect(roles((.email, false), (.phone, false)) == SignupRoles(required: [], optional: [.email, .phone]))
        #expect(roles() == SignupRoles(required: []))
    }

    @Test func aKindWithNoScreens_isLeftOutOfBothLists() {
        #expect(roles((.email, true), (.username, true)).required == [.email])
        #expect(roles((.email, true), (.username, false)) == SignupRoles(required: [.email], optional: []))
        #expect(roles((.username, true)).all.isEmpty)
    }

    @Test func aKindListedTwice_countsOnce_andRequiredWins() {
        let read = roles((.email, false), (.email, true), (.phone, false), (.phone, false))
        #expect(read == SignupRoles(required: [.email], optional: [.phone]))
    }

    @Test func allListsRequiredKindsFirst() {
        #expect(SignupRoles(required: [.phone], optional: [.email]).all == [.phone, .email])
    }
}
