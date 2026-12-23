@testable import Auth0UniversalComponents
import Testing

/// The rule for asking "text or call?", and how an offer carries the ways the server listed.
@Suite
struct PhoneEnrollmentWayRuleTests {

    // MARK: Whether to ask

    @Test func twoWays_areAsked() {
        #expect(PhoneEnrollmentWayRule.asks([.text, .voice]))
        #expect(PhoneEnrollmentWayRule.asks([.voice, .text]), "the order the server lists them in doesn't matter")
    }

    @Test(arguments: [[PhoneEnrollmentWay.text], [.voice]])
    func oneWay_isNotAsked(offered: [PhoneEnrollmentWay]) {
        #expect(!PhoneEnrollmentWayRule.asks(offered))
    }

    @Test func noWay_isNotAsked() {
        #expect(!PhoneEnrollmentWayRule.asks([]))
    }

    @Test(arguments: [[PhoneEnrollmentWay.text, .text], [.voice, .voice]])
    func theSameWayListedTwice_isStillOneWay_andNotAsked(offered: [PhoneEnrollmentWay]) {
        #expect(!PhoneEnrollmentWayRule.asks(offered), "a choice between a way and itself is no choice")
    }

    // MARK: Which is first

    @Test func textIsFirst_whenListed() {
        #expect(PhoneEnrollmentWayRule.initial([.text, .voice]) == .text)
        #expect(PhoneEnrollmentWayRule.initial([.voice, .text]) == .text, "text even when the server lists voice first")
        #expect(PhoneEnrollmentWayRule.initial([.text]) == .text)
    }

    @Test func aVoiceOnlyPhone_startsOnVoice() {
        #expect(PhoneEnrollmentWayRule.initial([.voice]) == .voice, "nothing is asked, so it must be the call")
    }

    @Test func noWayAtAll_fallsBackToText_neverToACall() {
        #expect(PhoneEnrollmentWayRule.initial([]) == .text)
    }

    // MARK: What an offer carries

    private func offer(_ info: [String: String]) -> MfaFactorOffer {
        MfaFactorOffer(id: "phoneEnrollment:0", factor: .phoneEnrollment, label: nil, info: info)
    }

    @Test(arguments: [[PhoneEnrollmentWay.text], [.voice], [.text, .voice]])
    func theWaysAnOfferCarries_comeBackAsListed(ways: [PhoneEnrollmentWay]) {
        let carried = offer(PhoneEnrollmentWay.offerInfo(for: ways))

        #expect(PhoneEnrollmentWay.listed(in: carried) == ways)
    }

    @Test func theWays_comeBackTextFirst_onceEach_whateverTheOrderTheyWereSaidIn() {
        let said = offer(PhoneEnrollmentWay.offerInfo(for: [.voice, .text]))

        #expect(PhoneEnrollmentWay.listed(in: said) == [.text, .voice])
        #expect(PhoneEnrollmentWay.listed(in: offer(["ways": "voice,voice,text"])) == [.text, .voice])
    }

    @Test(arguments: [[:], ["ways": ""], ["ways": "carrierPigeon"], ["other": "text,voice"]])
    func anOfferThatListsNothingWeKnow_isATextOnly_asItAlwaysWas(info: [String: String]) {
        #expect(PhoneEnrollmentWay.listed(in: offer(info)) == [.text])
    }

    @Test func aWayWeDontKnow_isLeftOut_andTheRestStays() {
        #expect(PhoneEnrollmentWay.listed(in: offer(["ways": "carrierPigeon,voice"])) == [.voice])
    }

    @Test func eachWay_hasItsOwnPhoneCodeDelivery() {
        #expect(PhoneEnrollmentWay.text.delivery == .text)
        #expect(PhoneEnrollmentWay.voice.delivery == .voice)
        for way in PhoneEnrollmentWay.allCases {
            #expect(PhoneEnrollmentWay(way.delivery) == way, "the mapping goes both ways")
        }
    }
}
