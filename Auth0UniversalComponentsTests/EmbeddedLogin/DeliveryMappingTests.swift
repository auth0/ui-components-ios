@testable import Auth0UniversalComponents
import Auth0
import Testing

/// How a way of sending a code is named to the SDK and read back from it. The sign-in and the sign-up share the type,
/// so a way added to it is held to every mapping here.
@Suite
struct DeliveryMappingTests {

    @Test(arguments: PhoneDeliveryMethod.allCases)
    func aPhoneMethod_isReadBackAsTheSameWay(_ method: PhoneDeliveryMethod) {
        #expect(CodeDelivery(method).phoneMethod == method)
    }

    @Test(arguments: [(CodeDelivery.text, OtpChannel.sms), (.voice, .voice), (.email, .email)])
    func aWay_namesTheChannelOfItsCodePrompt(_ way: CodeDelivery, _ channel: OtpChannel) {
        #expect(way.channel == channel)
    }

    @Test func aPhonePrompt_isReadBackAsItsWay_andNoOtherChannelIs() {
        #expect(CodeDelivery(phoneChannel: .sms) == .text)
        #expect(CodeDelivery(phoneChannel: .voice) == .voice)
        #expect(CodeDelivery(phoneChannel: .email) == nil, "an email isn't a phone's")
        #expect(CodeDelivery(phoneChannel: .totp) == nil)
    }

    @Test func anEmail_hasNoPhoneMethod() {
        #expect(CodeDelivery.email.phoneMethod == nil)
    }

    /// Every way is named to the SDK or is the email: none is dropped without anyone deciding so.
    @Test(arguments: CodeDelivery.allCases)
    func everyWay_isAnEmailOrHasAPhoneMethod(_ way: CodeDelivery) {
        #expect(way == .email || way.phoneMethod != nil)
    }
}
