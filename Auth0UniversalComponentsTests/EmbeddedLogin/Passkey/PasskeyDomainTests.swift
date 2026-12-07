import Auth0
@testable import Auth0UniversalComponents
import Foundation
import Testing

/// The pure pieces of passkey sign-in: reading the offer, keeping it, and reading the server's answer.
@Suite struct PasskeyChallengeTests {

    private typealias Fix = PasskeyFixtures

    @Test func theOffer_isReadAsSent() throws {
        let credential = Data([9, 8, 7])
        let offer = Fix.offer(userVerification: "required", allowCredentials: ["CQgH"])   // base64url of 9, 8, 7
        let challenge = try #require(PasskeyChallenge(offeredIn: Fix.nextActions([Fix.identifyEmail, offer])))

        #expect(challenge.relyingPartyID == Fix.relyingParty)
        #expect(challenge.challenge == Fix.challengeBytes)
        #expect(challenge.allowedCredentialIDs == [credential])
        #expect(challenge.userVerification == .required)
    }

    @Test(arguments: [("preferred", PasskeyChallenge.UserVerification.preferred), ("discouraged", .discouraged)])
    func eachUserVerification_isKept(raw: String, expected: PasskeyChallenge.UserVerification) throws {
        let challenge = try #require(PasskeyChallenge(offeredIn: Fix.nextActions([Fix.offer(userVerification: raw)])))
        #expect(challenge.userVerification == expected)
    }

    @Test func aMenuWithoutAnOffer_hasNoChallenge() {
        #expect(PasskeyChallenge(offeredIn: Fix.nextActions([Fix.identifyEmail])) == nil)
    }

    @Test func printing_neverShowsTheChallenge() {
        let challenge = Fix.challenge
        for text in [String(describing: challenge), String(reflecting: challenge), dumped(challenge)] {
            #expect(!text.contains(Fix.challengeText))
            #expect(!text.contains("99, 104, 97"), "no raw bytes either")
        }
        #expect(String(describing: challenge).contains(Fix.relyingParty))
    }

    @Test func printing_neverShowsThePasskey() {
        let assertion = Fix.assertion
        for text in [String(describing: assertion), String(reflecting: assertion), dumped(assertion)] {
            #expect(!text.contains("credentialID") && !text.contains("signature") && !text.contains("bytes"))
        }
    }

    private func dumped(_ value: Any) -> String {
        var text = ""
        dump(value, to: &text)
        return text
    }
}

private extension PasskeyFixtures {
    static let identifyEmail = EmbeddedAuthFixtures.identifyEmail
}

@Suite struct PasskeyOfferTests {

    private typealias Fix = PasskeyFixtures

    @Test func aNewMenu_replacesTheOffer_andOneWithoutAnEndsIt() {
        var offer = PasskeyOffer()
        offer.update(from: Fix.nextActions([Fix.offer()]))
        #expect(offer.challenge == Fix.challenge)

        offer.update(from: Fix.nextActions([Fix.offer(challenge: "bmV3")]))
        #expect(offer.challenge?.challenge == Data("new".utf8))

        offer.update(from: Fix.nextActions([EmbeddedAuthFixtures.challengeEmail]))
        #expect(offer.challenge == nil, "something else was submitted")
    }

    @Test func aChallenge_isAnsweredOnce() {
        var offer = PasskeyOffer()
        offer.update(from: Fix.nextActions([Fix.offer()]))

        #expect(offer.spend() == Fix.challenge)
        #expect(offer.spend() == nil)
        #expect(offer.challenge == nil)
    }
}

@Suite struct PasskeyRejectionTests {

    private typealias Fix = EmbeddedAuthFixtures

    @Test func anUnverifiedPasskey_canBeTriedAgain() {
        #expect(PasskeyRejection.failure(for: PasskeyFixtures.rejected(next: [PasskeyFixtures.offer()]))
                == .passkeyFailed)
    }

    @Test func aPasskeyTheSDKCantSend_canBeTriedAgain() {
        #expect(PasskeyRejection.failure(for: PasskeyFixtures.invalidInput) == .passkeyFailed)
    }

    @Test func aLostConnection_saysSo() {
        #expect(PasskeyRejection.failure(for: Fix.network) == .passkeyConnectionLost)
    }

    @Test func anythingElse_isNotTheButtonsToShow() {
        #expect(PasskeyRejection.failure(for: Fix.needs([Fix.verifyTOTP])) == nil, "MFA comes next")
        #expect(PasskeyRejection.failure(for: Fix.rateLimited) == nil)
        #expect(PasskeyRejection.failure(for: Fix.terminal("access_denied", description: "denied")) == nil)
    }

    @Test func theFailures_areTheButtons_andHaveTheirWords() {
        for failure in [AuthFailure.passkeyFailed, .passkeyUnavailable, .passkeyConnectionLost] {
            #expect(failure.isPasskeyFailure)
            #expect(failure.message(for: .email) == failure.message(for: .phone), "nothing typed is named")
        }
        #expect(!AuthFailure.invalidCode.isPasskeyFailure)
        #expect(AuthFailure.passkeyFailed.message(for: .email)
                == "We couldn't log you in with your passkey. Try again or log in another way.")
    }
}
