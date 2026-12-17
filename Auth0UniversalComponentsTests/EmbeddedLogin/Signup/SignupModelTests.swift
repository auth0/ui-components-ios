import Auth0
import Testing
@testable import Auth0UniversalComponents

@Suite struct SignupOfferTests {

    @Test func aRequiredEmail_isSupported() {
        #expect(SignupOffer.of((.email, true)).isSupported())
    }

    @Test func anOptionalPhone_besideARequiredEmail_isLeftOut_butSupported() {
        #expect(SignupOffer.of((.email, true), (.phone, false)).isSupported())
    }

    @Test func aRequiredPhone_isSupported() {
        #expect(SignupOffer.of((.phone, true)).isSupported())
        #expect(SignupOffer.of((.email, false), (.phone, true)).roles.required == [.phone])
    }

    @Test func twoRequired_areSupported() {
        #expect(SignupOffer.of((.email, true), (.phone, true)).isSupported())
    }

    @Test(arguments: [
        [(IdentifierType.username, true)],                    // a kind with no screens
        [(IdentifierType.email, false)],                      // nothing required
        []
    ] as [[(IdentifierType, Bool)]])
    func anythingElse_isNotSupported(identifiers: [(IdentifierType, Bool)]) {
        let offer = SignupOffer(identifiers.map { SignupIdentifier(type: $0.0, isRequired: $0.1) })
        #expect(!offer.isSupported())
    }

    // MARK: Passkey (this flow can't create one)

    @Test func aRequiredPasskey_isNotSupported() throws {
        let menu: [NextAction] = [.signup(identifiers: [SignupIdentifier(type: .email, isRequired: true)],
                                          passwordRequirement: .none, passkeyRequirement: .required)]
        let offer = try #require(SignupOffer(in: menu))
        #expect(offer.requiresPasskey)
        #expect(!offer.isSupported())
    }

    @Test(arguments: [CredentialRequirement.optional, .none])
    func anOptionalOrNoPasskey_isLeftOut_andSupported(passkey: CredentialRequirement) throws {
        let menu: [NextAction] = [.signup(identifiers: [SignupIdentifier(type: .email, isRequired: true)],
                                          passwordRequirement: .none, passkeyRequirement: passkey)]
        let offer = try #require(SignupOffer(in: menu))
        #expect(!offer.requiresPasskey)
        #expect(offer.isSupported())
    }
}

@Suite struct SignupMenuTests {

    @Test func theMenuAfterSignup_asksForTheEmail() {
        let menu = SignupMenu([.identifyEmail])
        #expect(menu.askedFor == [.email])
        #expect(menu.challenge == nil)
        #expect(!menu.canConfirm)
    }

    @Test func theMenuAfterIdentify_offersACode_andStillAllowsEditing() {
        let menu = SignupMenu([.challengeEmail(index: 0, identifier: "us**@ex***.com"), .identifyEmail])
        #expect(menu.challenge == SignupChallenge(index: 0))
        #expect(menu.askedFor == [.email])
        #expect(!menu.canConfirm)
    }

    @Test func theMenuAfterTheCode_offersToCreateTheAccount() {
        let menu = SignupMenu([.confirmSignup(password: nil, passkey: nil)])
        #expect(menu.canConfirm)
        #expect(menu.askedFor.isEmpty)
        #expect(menu.challenge == nil)
    }

    @Test func entriesThatAreNotSignups_areIgnored() {
        let menu = SignupMenu([.verifyOTP(channel: .email, identifier: nil), .identifyUsername,
                               .unknown(rawAction: "x")])
        #expect(menu == SignupMenu([]))
    }
}

@Suite struct SignupFailureTests {

    private typealias Fixtures = EmbeddedAuthFixtures

    @Test(arguments: [
        (Fixtures.needs([Fixtures.identifyEmail], subReason: "invalid_email"), SignupFailure.invalidEmail),
        (Fixtures.needs([Fixtures.identifyPhone], subReason: "invalid_phone"), .invalidPhone),
        (Fixtures.needs([Fixtures.identifyPhone], subReason: "Invalid phone format."), .invalidPhone),
        (Fixtures.needs([Fixtures.identifyEmail], subReason: "Invalid email format."), .invalidEmail),
        (Fixtures.terminal("invalid_request", description: "Invalid phone format.", statusCode: 400),
         .identifierRejected),
        (Fixtures.needs([Fixtures.verifyEmail], subReason: "invalid_identifier_or_code"), .invalidCode),
        (Fixtures.needs([Fixtures.verifyEmail], subReason: "invalid_code"), .invalidCode),
        (Fixtures.rateLimited, .tooManyAttempts),
        (Fixtures.terminal("session_expired", description: "expired"), .ended),
        (Fixtures.terminal("server_error", description: "boom", statusCode: 500), .ended),
        (Fixtures.terminal("invalid_request", description: "bad", statusCode: 400), .ended),
        (Fixtures.terminal("access_denied", description: "too_many_wrong_otp_attempts"), .tooManyWrongCodes),
        (Fixtures.terminal("access_denied", description: "too_many_resend_attempts"), .tooManyCodesRequested),
        (Fixtures.terminal("access_denied", description: "challenge_expired"), .codeExpired),
        (Fixtures.terminal("access_denied", description: "denied"), .denied(serverText: nil))
    ] as [(EmbeddedAuthError, SignupFailure)])
    func theServersAnswer_isReadAsTheRightFailure(error: EmbeddedAuthError, expected: SignupFailure) {
        #expect(SignupFailure(error) == expected)
    }

    /// Words about a code or something else, even naming an email or a phone, are not a rejected identifier.
    @Test func aSentenceThatOnlyMentionsAnIdentifier_isNotARejectedIdentifier() {
        let aboutTheCode = Fixtures.needs([Fixtures.verifyEmail], subReason: "Invalid code. Check your email.")
        #expect(SignupFailure(aboutTheCode) == nil)
        #expect(SignupFailure(Fixtures.terminal("invalid_request", description: "Missing phone", statusCode: 400))
                == .ended)
        #expect(SignupFailure(Fixtures.terminal("invalid_request", description: "Invalid email format.",
                                                statusCode: 400)) == .identifierRejected)
    }

    @Test func aPlainContinuation_isNotAFailure() {
        #expect(SignupFailure(Fixtures.needs([Fixtures.identifyEmail])) == nil)
        #expect(SignupFailure(Fixtures.network) == nil)
    }

    /// The SDK clears its session on every failure but a continuation or a network error, so only those can go on.
    @Test func onlyTheOnesTheUserCanFix_stayOnTheScreen() {
        let stays: [SignupFailure] = [.invalidEmail, .invalidPhone, .invalidCode, .codeNotSent]
        let ends: [SignupFailure] = [.identifierRejected, .tooManyAttempts, .tooManyWrongCodes, .codeExpired,
                                     .tooManyCodesRequested,
                                     .denied(serverText: nil), .ended]
        #expect(stays.allSatisfy { !$0.endsSignup })
        #expect(ends.allSatisfy { $0.endsSignup })
    }
}
