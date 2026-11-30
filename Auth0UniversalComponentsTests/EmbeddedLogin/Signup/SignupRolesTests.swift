import Auth0
import Testing
@testable import Auth0UniversalComponents

@Suite struct SignupRolesTests {

    private func offer(_ identifiers: (IdentifierType, Bool)...) -> SignupOffer {
        SignupOffer(identifiers.map { SignupIdentifier(type: $0.0, isRequired: $0.1) })
    }

    @Test func bothRequired_areRead_emailFirst() {
        let offer = offer((.phone, true), (.email, true))
        #expect(offer.roles == SignupRoles(required: [.email, .phone], optional: []))
        #expect(offer.required == [.email, .phone])
        #expect(offer.isSupported)
    }

    @Test func oneOptional_isReadAsOptional_andTheOfferIsSupported() {
        let offer = offer((.email, true), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [.email], optional: [.phone]))
        #expect(offer.isSupported)
    }

    @Test func anOptionalEmail_besideARequiredPhone_isRead() {
        let offer = offer((.email, false), (.phone, true))
        #expect(offer.roles == SignupRoles(required: [.phone], optional: [.email]))
        #expect(offer.isSupported)
    }

    @Test func noneRequired_isNotSupported() {
        let offer = offer((.email, false), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [], optional: [.email, .phone]))
        #expect(!offer.isSupported)
        #expect(!self.offer().isSupported)
    }

    @Test func aRequiredKindWithNoScreens_isNotSupported_evenBesideSupportedOnes() {
        let offer = offer((.email, true), (.username, true))
        #expect(offer.requiresUnsupportedKind)
        #expect(offer.roles.required == [.email])
        #expect(!offer.isSupported)
        #expect(!self.offer((.username, true)).isSupported)
    }

    @Test func anOptionalKindWithNoScreens_isIgnored() {
        let offer = offer((.email, true), (.username, false))
        #expect(!offer.requiresUnsupportedKind)
        #expect(offer.roles == SignupRoles(required: [.email], optional: []))
        #expect(offer.isSupported)
    }

    @Test func aKindListedTwice_countsOnce_andRequiredWins() {
        let offer = offer((.email, false), (.email, true), (.phone, false), (.phone, false))
        #expect(offer.roles == SignupRoles(required: [.email], optional: [.phone]))
    }

    @Test func theOfferIsReadFromTheMenusSignupAction() {
        let actions: [NextAction] = [
            .signup(identifiers: [SignupIdentifier(type: .email, isRequired: true),
                                  SignupIdentifier(type: .phone, isRequired: false)]),
            .identifyEmail
        ]
        #expect(SignupOffer(in: actions)?.roles == SignupRoles(required: [.email], optional: [.phone]))
        #expect(SignupOffer(in: [.identifyEmail]) == nil)
    }

    @Test func allListsRequiredKindsFirst() {
        #expect(SignupRoles(required: [.phone], optional: [.email]).all == [.phone, .email])
    }
}
