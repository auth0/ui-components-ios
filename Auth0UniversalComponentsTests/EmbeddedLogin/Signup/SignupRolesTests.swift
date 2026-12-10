import Auth0
import Testing
@testable import Auth0UniversalComponents

@Suite struct SignupRolesTests {

    @Test func bothRequired_areRead_emailFirst() {
        let offer = SignupOffer.of((.phone, true), (.email, true))
        #expect(offer.roles == SignupRoles(required: [.email, .phone], optional: []))
        #expect(offer.roles.required == [.email, .phone])
        #expect(offer.isSupported())
    }

    @Test func oneOptional_isReadAsOptional_andTheOfferIsSupported() {
        let offer = SignupOffer.of((.email, true), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [.email], optional: [.phone]))
        #expect(offer.isSupported())
    }

    @Test func anOptionalEmail_besideARequiredPhone_isRead() {
        let offer = SignupOffer.of((.email, false), (.phone, true))
        #expect(offer.roles == SignupRoles(required: [.phone], optional: [.email]))
        #expect(offer.isSupported())
    }

    @Test func noneRequired_isNotSupported() {
        let offer = SignupOffer.of((.email, false), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [], optional: [.email, .phone]))
        #expect(!offer.isSupported())
        #expect(!SignupOffer.of().isSupported())
    }

    @Test func aRequiredKindWithNoScreens_isNotSupported_evenBesideSupportedOnes() {
        let offer = SignupOffer.of((.email, true), (.username, true))
        #expect(offer.requiresUnsupportedKind)
        #expect(offer.roles.required == [.email])
        #expect(!offer.isSupported())
        #expect(!SignupOffer.of((.username, true)).isSupported())
    }

    @Test func anOptionalKindWithNoScreens_isIgnored() {
        let offer = SignupOffer.of((.email, true), (.username, false))
        #expect(!offer.requiresUnsupportedKind)
        #expect(offer.roles == SignupRoles(required: [.email], optional: []))
        #expect(offer.isSupported())
    }

    @Test func aKindListedTwice_countsOnce_andRequiredWins() {
        let offer = SignupOffer.of((.email, false), (.email, true), (.phone, false), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [.email], optional: [.phone]))
    }

    @Test func theOfferIsReadFromTheMenusSignupAction() {
        let actions: [NextAction] = [
            .signup(identifiers: [SignupIdentifier(type: .email, isRequired: true),
                                  SignupIdentifier(type: .phone, isRequired: false)],
                    passwordRequirement: CredentialRequirement.none, passkeyRequirement: .none),
            .identifyEmail
        ]
        #expect(SignupOffer(in: actions)?.roles == SignupRoles(required: [.email], optional: [.phone]))
        #expect(SignupOffer(in: [.identifyEmail]) == nil)
    }

    @Test func allListsRequiredKindsFirst() {
        #expect(SignupRoles(required: [.phone], optional: [.email]).all == [.phone, .email])
    }
}
