@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

@Suite
@MainActor
struct EmbeddedTotpEnrollmentBindingTests {

    private typealias Fix = EmbeddedAuthFixtures

    private static let uri = "otpauth://totp/Acme:ada@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Acme"

    /// The continuation `enrollTotp` always answers with.
    private static func confirmTotp() -> [String: Any] { ["action": "action:confirm:totp:v1", "uri": uri] }

    private let client = StubEmbeddedAuthClient()
    private let delivery = StubCredentialsDelivery()
    private let gate = EmbeddedRequestGate()

    private func transport(menu: @escaping ([NextAction]) -> [MfaFactorOffer] = { _ in [] })
        -> EmbeddedTotpEnrollmentTransport {
        EmbeddedTotpEnrollmentTransport(client: client, stager: EmbeddedMfaStager(delivery: delivery), gate: gate,
                                        menu: menu)
    }

    // MARK: What it reads and advertises

    @Test func itOffersOneRow_whenTheServerOffersTheSetUp() {
        let offers = EmbeddedTotpEnrollmentBinding().offers(in: [.enrollTotp])

        #expect(offers.map(\.id) == ["totpEnrollment:0"])
        #expect(offers.map(\.factor) == [.totpEnrollment])
    }

    @Test func itOffersNothing_forAnythingElse() {
        #expect(EmbeddedTotpEnrollmentBinding().offers(in: [.enrollRecoveryCode, .verifyRecoveryCode]).isEmpty)
    }

    @Test func itAdvertisesWhatItNeeds() {
        #expect(EmbeddedTotpEnrollmentBinding().capabilities == [.enrollTotp, .confirmTotp])
    }

    // MARK: The key

    @Test func start_returnsTheKeyTheServerGives() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]

        let key = try await transport().start(while: { true })

        #expect(key.uri == Self.uri)
        #expect(key.secret == "JBSWY3DPEHPK3PXP")
        #expect(key.issuer == "Acme")
        #expect(key.accountName == "ada@example.com")
        #expect(client.calls == [.enrollTotp])
    }

    @Test func theKeysDescription_leavesEveryValueOut() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]

        let key = try await transport().start(while: { true })

        #expect(!"\(key)".contains("JBSWY3DPEHPK3PXP"))
        #expect(!"\(key)".contains("ada@example.com"))
        #expect(!String(reflecting: key).contains("JBSWY3DPEHPK3PXP"))
    }

    @Test func start_again_showsTheSameKey_withoutAskingTheServer() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]
        let sut = transport()

        let first = try await sut.start(while: { true })
        let second = try await sut.start(while: { true })

        #expect(first == second)
        #expect(client.calls == [.enrollTotp], "one request, one secret")
    }

    @Test func start_afterAnotherStepMovedTheSignInOn_asksAgain() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()]), Fix.needs([Self.confirmTotp()])]
        let sut = transport()
        _ = try await sut.start(while: { true })
        try await gate.run(challenging: "phoneEnrollment:0") {}      // the phone set-up sent its code

        _ = try await sut.start(while: { true })

        #expect(client.calls == [.enrollTotp, .enrollTotp])
    }

    @Test func start_withoutAKey_isUnexpected() async {
        client.enrollTotpResults = [Fix.needs([Fix.challengePush])]

        await #expect(throws: MfaError.unexpected(nil)) { try await transport().start(while: { true }) }
    }

    @Test func start_thatClosesTheLoop_isUnexpected() async {
        client.enrollTotpResults = [nil]

        await #expect(throws: MfaError.unexpected(nil)) { try await transport().start(while: { true }) }
    }

    @Test func start_withoutAConnection_isANetworkError_andIsAskedAgainNextTime() async throws {
        client.enrollTotpResults = [Fix.network, Fix.needs([Self.confirmTotp()])]
        let sut = transport()

        await #expect(throws: MfaError.network) { try await sut.start(while: { true }) }
        _ = try await sut.start(while: { true })

        #expect(client.calls == [.enrollTotp, .enrollTotp])
    }

    @Test func start_afterTheSessionEnded_isTheEnginesTokenError() async {
        client.enrollTotpResults = [Fix.noActiveSession]

        await #expect(throws: MfaError.tokenInvalid) { try await transport().start(while: { true }) }
    }

    // MARK: The first code

    @Test func confirm_withTheRightCode_isVerified() async throws {
        client.confirmTotpResults = [.success(Credentials())]

        #expect(try await transport().confirm(code: "123456", while: { true }) == .verified)
        #expect(client.calls == [.confirmTotp(code: "123456")])
    }

    @Test(arguments: ["invalid_code", "invalid_identifier_or_code"])
    func confirm_withAWrongCode_isRejected_andTheKeyStillHolds(reason: String) async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]
        client.confirmTotpResults = [.failure(Fix.needs([Self.confirmTotp()], subReason: reason))]
        let sut = transport()
        _ = try await sut.start(while: { true })

        #expect(try await sut.confirm(code: "000000", while: { true }) == .rejected)
        _ = try await sut.start(while: { true })

        #expect(client.calls == [.enrollTotp, .confirmTotp(code: "000000")], "the same key, no second request")
    }

    @Test func confirm_whenTheServerAsksForARecoveryCode_isAnotherFactor() async throws {
        client.confirmTotpResults = [.failure(Fix.needs([["action": "action:enroll:recovery-code:v1"]]))]
        let sut = transport(menu: { EmbeddedRecoveryCodeEnrollmentBinding().offers(in: $0) })

        let answer = try await sut.confirm(code: "123456", while: { true })

        guard case let .anotherFactor(offers) = answer else {
            Issue.record("expected another factor, got \(answer)")
            return
        }
        #expect(offers.map(\.id) == ["recovery_code_enrollment:0"])
    }

    @Test func confirm_withAnyOtherAnswer_isUnexpected() async {
        client.confirmTotpResults = [.failure(Fix.needs([Self.confirmTotp()], subReason: "too_many_requests"))]

        await #expect(throws: MfaError.unexpected(nil)) {
            try await transport().confirm(code: "123456", while: { true })
        }
    }

    @Test func confirm_withoutAConnection_isANetworkError() async {
        client.confirmTotpResults = [.failure(Fix.network)]

        await #expect(throws: MfaError.network) { try await transport().confirm(code: "123456", while: { true }) }
    }

    // MARK: The key is let go, and an empty secret is none

    @Test func aFailureThatEndsTheFactor_letsTheKeyGo_soTheNextStartAsksAgain() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()]), Fix.needs([Self.confirmTotp()])]
        client.confirmTotpResults = [.failure(Fix.needs([Self.confirmTotp()], subReason: "too_many_requests"))]
        let sut = transport()
        _ = try await sut.start(while: { true })

        await #expect(throws: MfaError.unexpected(nil)) { try await sut.confirm(code: "123456", while: { true }) }
        _ = try await sut.start(while: { true })

        #expect(client.calls == [.enrollTotp, .confirmTotp(code: "123456"), .enrollTotp])
    }

    @Test func aLostConnectionWhileChecking_keepsTheKey() async throws {
        client.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]
        client.confirmTotpResults = [.failure(Fix.network)]
        let sut = transport()
        _ = try await sut.start(while: { true })

        await #expect(throws: MfaError.network) { try await sut.confirm(code: "123456", while: { true }) }
        _ = try await sut.start(while: { true })

        #expect(client.calls == [.enrollTotp, .confirmTotp(code: "123456")], "the same key, no second request")
    }

    @Test func anEmptySecret_isNoSecret() async throws {
        let withoutSecret: [String: Any] = ["action": "action:confirm:totp:v1",
                                           "uri": "otpauth://totp/Acme:ada@example.com?secret=&issuer=Acme"]
        client.enrollTotpResults = [Fix.needs([withoutSecret])]

        let key = try await transport().start(while: { true })

        #expect(key.secret == nil)
    }

    // MARK: Against a server that ends the sign-in on a failure, as the SDK does

    private typealias Server = (SessionAwareEmbeddedAuthClient, EmbeddedTotpEnrollmentTransport)

    private func againstASessionAwareServer() async -> Server {
        let server = SessionAwareEmbeddedAuthClient()
        server.scripted.authorizeResults = [Fix.needs([Self.confirmTotp()])]
        try? await server.authorize(connection: "db")
        let sut = EmbeddedTotpEnrollmentTransport(client: server, stager: EmbeddedMfaStager(delivery: delivery),
                                                  gate: gate, menu: { _ in [] })
        return (server, sut)
    }

    @Test func tryAgain_afterALostConnection_reachesTheServer_onTheSameSignIn() async throws {
        let (server, sut) = await againstASessionAwareServer()
        server.scripted.enrollTotpResults = [Fix.network, Fix.needs([Self.confirmTotp()])]

        await #expect(throws: MfaError.network) { try await sut.start(while: { true }) }
        let key = try await sut.start(while: { true })

        #expect(key.uri == Self.uri)
        #expect(server.calls.filter { $0 == .enrollTotp }.count == 2)
    }

    @Test func aWrongCode_thenTheRightOne_reachesTheServer_onTheSameSignIn() async throws {
        let (server, sut) = await againstASessionAwareServer()
        server.scripted.enrollTotpResults = [Fix.needs([Self.confirmTotp()])]
        server.scripted.confirmTotpResults = [.failure(Fix.needs([Self.confirmTotp()], subReason: "invalid_code")),
                                              .success(Credentials())]
        _ = try await sut.start(while: { true })

        #expect(try await sut.confirm(code: "000000", while: { true }) == .rejected)
        #expect(try await sut.confirm(code: "123456", while: { true }) == .verified)
    }

    @Test func aLostConnectionWhileChecking_thenTheSameCodeAgain_reachesTheServer() async throws {
        let (server, sut) = await againstASessionAwareServer()
        server.scripted.confirmTotpResults = [.failure(Fix.network), .success(Credentials())]

        await #expect(throws: MfaError.network) { try await sut.confirm(code: "123456", while: { true }) }

        #expect(try await sut.confirm(code: "123456", while: { true }) == .verified)
    }
}
