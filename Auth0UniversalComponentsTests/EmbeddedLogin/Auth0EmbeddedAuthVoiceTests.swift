@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// Codes that are called in: the interactor chooses how a phone gets its code, and reports how it was sent.
@Suite
@MainActor
struct Auth0EmbeddedAuthVoiceTests {

    private typealias Fix = EmbeddedAuthFixtures

    private let email = "sarah.doe@atko.email"
    private let phone = "+14233530900"
    private let client = StubEmbeddedAuthClient()
    private let store = StubCredentialsDelivery()

    private func makeSUT() -> Auth0EmbeddedAuthInteractor {
        Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: store, connection: "email")
    }

    @Test func discover_mapsAVoicePromptToPhoneOTP() async throws {
        client.authorizeResults = [Fix.needs([Fix.verifyVoice])]
        #expect(try await makeSUT().discover() == [.phoneOTP(connection: "email")])
    }

    /// With no choice made, the way the server lists first is the way the code goes: nothing here prefers one.
    @Test(arguments: [(["text", "voice"], CodeDelivery.text), (["voice", "text"], .voice)])
    func startOTP_phone_withNoChoice_usesTheServersFirstWay(_ listed: [String], _ way: CodeDelivery) async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs([Fix.challengePhone(methods: listed)])]
        client.challengePhoneResults = [Fix.needs([way == .text ? Fix.verifySMS : Fix.verifyVoice])]
        let sut = makeSUT()
        _ = try await sut.discover()
        let sent = try await sut.startOTP(connection: "email", identifier: .phone(phone))
        #expect(client.calls.last == .challengePhone(index: 0, deliveryMethod: way == .text ? .text : .voice))
        #expect(sent.method == way)
    }

    // MARK: The choice

    /// Once the number is identified: what it takes, and its number as the server masked it.
    private func identified(_ actions: [[String: Any]], as identifier: LoginIdentifier? = nil)
        async throws -> (Auth0EmbeddedAuthInteractor, LoginIdentifier) {
        let identifier = identifier ?? .phone(phone)
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs(actions)]
        let sut = makeSUT()
        _ = try await sut.discover()
        _ = try await sut.identify(connection: "email", identifier: identifier)
        return (sut, identifier)
    }

    @Test(arguments: [(["text", "voice"], [CodeDelivery.text, .voice]), (["voice", "text"], [.voice, .text])])
    func aNumberThatTakesBoth_isOfferedAChoice_inTheServersOrder(
        _ listed: [String], _ ways: [CodeDelivery]
    ) async throws {
        let (sut, identifier) = try await identified([Fix.challengePhone(methods: listed)])
        #expect(sut.deliveryChoice(for: identifier) == DeliveryChoice(destination: "(4**)***-*900", ways: ways))
    }

    /// A choice describes one phone, so the number shown is the number every way goes to: the first that takes any.
    @Test func aChoice_describesOnePhone() async throws {
        let (sut, identifier) = try await identified([
            Fix.challengePhone(index: 0, masked: "(5**)***-*111", methods: []),
            Fix.challengePhone(index: 1, masked: "(4**)***-*900", methods: ["voice", "text"]),
            Fix.challengePhone(index: 2, masked: "(6**)***-*222", methods: ["text"])
        ])
        #expect(sut.deliveryChoice(for: identifier)
                == DeliveryChoice(destination: "(4**)***-*900", ways: [.voice, .text]))
    }

    /// One way is still reported: it is how the code goes when the user isn't asked, and what a button for it says.
    @Test(arguments: [("text", CodeDelivery.text), ("voice", .voice)])
    func aNumberWithOneWay_reportsThatWay(_ listed: String, _ way: CodeDelivery) async throws {
        let (sut, identifier) = try await identified([Fix.challengePhone(methods: [listed])])
        #expect(sut.deliveryChoice(for: identifier) == DeliveryChoice(destination: "(4**)***-*900", ways: [way]))
    }

    @Test func aCodeTheServerHasAlreadySent_isNotOfferedAChoice() async throws {
        let (sut, identifier) = try await identified([Fix.verifySMS])
        #expect(sut.deliveryChoice(for: identifier) == nil)
    }

    @Test func anEmail_isNeverOfferedAChoice() async throws {
        let (sut, _) = try await identified([Fix.challengePhone()])
        #expect(sut.deliveryChoice(for: .email(email)) == nil)
    }

    /// The choice is how the number is sent its code, so the way the user picked is the way that is asked for.
    @Test func startOTP_afterAChoice_sendsThatWay() async throws {
        let (sut, identifier) = try await identified([Fix.challengePhone(index: 2)])
        client.challengePhoneResults = [Fix.needs([Fix.verifyVoice])]
        let sent = try await sut.startOTP(connection: "email", identifier: identifier, method: .voice)
        #expect(client.calls == [
            .authorize(connection: "email"), .identify(phone, type: .phone),
            .challengePhone(index: 2, deliveryMethod: .voice)
        ], "no second identify: the number was identified for the choice")
        #expect(sent == CodeSent(destination: "+1***99", method: .voice))
    }

    /// A number that takes no texts is called at once, with nothing to choose.
    @Test func startOTP_voiceOnlyPhone_callsAtOnce() async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs([Fix.challengePhone(methods: ["voice"])])]
        client.challengePhoneResults = [Fix.needs([Fix.verifyVoice])]
        let sut = makeSUT()
        _ = try await sut.discover()
        let sent = try await sut.startOTP(connection: "email", identifier: .phone(phone))
        #expect(client.calls.last == .challengePhone(index: 0, deliveryMethod: .voice))
        #expect(sent.method == .voice)
    }

    @Test func startOTP_voiceOnlyPhone_askedForAText_throwsCodeNotSent() async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs([Fix.challengePhone(methods: ["voice"])])]
        let sut = makeSUT()
        _ = try await sut.discover()
        await #expect(throws: AuthFailure.codeNotSent) {
            try await sut.startOTP(connection: "email", identifier: .phone(phone), method: .text)
        }
        #expect(!client.calls.contains { if case .challengePhone = $0 { return true } else { return false } })
    }

    @Test func startOTP_phone_alreadyCalled_sendsNothingMore() async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs([Fix.verifyVoice])]
        let sut = makeSUT()
        _ = try await sut.discover()
        let sent = try await sut.startOTP(connection: "email", identifier: .phone(phone))
        #expect(sent == CodeSent(destination: "+1***99", method: .voice))
        #expect(client.calls == [.authorize(connection: "email"), .identify(phone, type: .phone)])
    }

    /// A phone that lists no way to send a code, and none already sent, has nothing to be asked for.
    @Test(arguments: [[Fix.verifyPassword], [Fix.challengePhone(methods: [])]])
    func startOTP_phoneWithNothingToSend_throwsCodeNotSent(_ actions: [[String: Any]]) async throws {
        let (sut, identifier) = try await identified(actions)
        await #expect(throws: AuthFailure.codeNotSent) {
            try await sut.startOTP(connection: "email", identifier: identifier)
        }
        #expect(!client.calls.contains { if case .challengePhone = $0 { return true } else { return false } })
    }

    @Test func startOTP_email_ignoresTheMethod() async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyEmail])]
        client.identifyResults = [Fix.needs([Fix.challengeEmail])]
        client.challengeEmailResults = [Fix.needs([Fix.verifyEmail])]
        let sut = makeSUT()
        _ = try await sut.discover()
        let sent = try await sut.startOTP(connection: "email", identifier: .email(email), method: .voice)
        #expect(sent == CodeSent())
        #expect(client.calls.last == .challengeEmail(index: 1))
    }

    /// A code that was called in is checked like a texted one, and its expiry is shown on the code screen too.
    @Test func expiredCalledCode_isInline() async throws {
        client.authorizeResults = [Fix.needs([Fix.identifyPhone])]
        client.identifyResults = [Fix.needs([Fix.challengePhone(methods: ["voice"])])]
        client.challengePhoneResults = [Fix.needs([Fix.verifyVoice])]
        client.verifyOtpResults = [.failure(Fix.terminal("access_denied", description: "challenge_expired"))]
        let sut = makeSUT()
        _ = try await sut.discover()
        try await sut.startOTP(connection: "email", identifier: .phone(phone))
        await #expect(throws: AuthFailure.codeExpired) { try await sut.verifyOTP(code: "123456") }
        #expect(client.calls.contains(.verifyOtp(code: "123456", type: .oob)))
    }
}
