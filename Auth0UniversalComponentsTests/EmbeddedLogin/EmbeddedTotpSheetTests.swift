@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// The authenticator app's sheet through the whole sign-in, against a client that ends the session on every failure
/// but a continuation, a network error or the SDK's own input check, as the SDK does. A retry that would hit a dead
/// session passes against the plain stub, so every retry here goes through this one.
@Suite
@MainActor
struct EmbeddedTotpSheetTests {

    private typealias Fix = EmbeddedAuthFixtures

    private let client = SessionAwareEmbeddedAuthClient()
    private let store = StubCredentialsDelivery()
    private let clock = RecordingMfaClock()

    /// Signs in with an email code, then answers it with a menu of the app's code and push (a list, so the code is
    /// asked on a sheet over it), or of the app's code alone.
    private func signIn(menu: [[String: Any]]) async -> LoginFlowCoordinator {
        clock.suspends = true
        client.scripted.authorizeResults = [Fix.needs([Fix.identifyEmail])]
        client.scripted.identifyResults = [Fix.needs([Fix.challengeEmail])]
        client.scripted.challengeEmailResults = [Fix.needs([Fix.verifyEmail])]
        client.scripted.verifyOtpResults = [.failure(Fix.needs(menu))] + client.scripted.verifyOtpResults
        let provider = EmbeddedMfaStep(clock: clock, bindings: [
            EmbeddedPushBinding(policy: PushPollingPolicy(resendCooldownSeconds: 0)), EmbeddedTotpBinding()
        ])
        let interactor = Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: store, connection: "email")
        let sut = LoginFlowCoordinator(interactor: interactor, additionalStep: provider)
        await sut.send(.start)
        await sut.send(.submitIdentifier(.email("sudhanshu.vohra@okta.com")))
        await sut.send(.submitOTP(code: "111111"))
        return sut
    }

    private func mfaStep(_ sut: LoginFlowCoordinator) -> MfaStep? {
        (sut.additionalStep as? EmbeddedMfaSession)?.controller.step
    }

    private func list(_ sut: LoginFlowCoordinator) -> AuthenticatorListModel? {
        if case let .authenticatorList(model)? = mfaStep(sut) { return model }
        return nil
    }

    private func sheet(_ sut: LoginFlowCoordinator) -> MfaFactorStep? {
        if case let .factor(step)? = mfaStep(sut) { return step }
        return nil
    }

    private func code(_ sut: LoginFlowCoordinator) -> TotpChallengeModel? {
        sheet(sut)?.model as? TotpChallengeModel
    }

    private func reach(_ step: String, sourceLocation: SourceLocation = #_sourceLocation,
                       _ condition: () -> Bool) async {
        await eventually(condition)
        #expect(condition(), "never reached: \(step)", sourceLocation: sourceLocation)
    }

    /// The codes sent to the server, without the email code that opened the step.
    private var sentCodes: [String] {
        client.calls.compactMap { if case let .verifyOtp(code, .totp) = $0 { return code } else { return nil } }
    }

    private func openTheSheet(_ sut: LoginFlowCoordinator) async {
        await reach("the factor list") { list(sut) != nil }
        list(sut)?.select("totp")
        await reach("the code sheet") { code(sut) != nil }
    }

    @Test func aWrongCode_keepsTheSheetOpen_andTheNextCodeSignsIn() async {
        client.scripted.verifyOtpResults = [
            .failure(Fix.needs([Fix.verifyTOTP, Fix.challengePush], subReason: "invalid_code")),
            .success(Credentials(accessToken: "totp"))
        ]
        let sut = await signIn(menu: [Fix.verifyTOTP, Fix.challengePush])
        await openTheSheet(sut)
        #expect(sheet(sut)?.behind != nil, "the code is on a sheet over the list")

        code(sut)?.submit("000000")
        await reach("the rejection") { code(sut)?.isCodeRejected == true }
        #expect(sheet(sut)?.behind != nil, "the sheet is still up")
        #expect(sheet(sut)?.isLocked == false, "and can be used again")
        #expect(store.delivered.isEmpty)

        code(sut)?.submit("123456")
        await reach("the sign-in") { sut.step == .authenticated }
        #expect(sentCodes == ["000000", "123456"])
        #expect(store.delivered.map(\.accessToken) == ["totp"], "handed to the app once")
    }

    @Test func aDroppedConnection_keepsTheSession_soTheSameCodeCanBeSentAgain() async {
        client.scripted.verifyOtpResults = [.failure(Fix.network), .success(Credentials(accessToken: "totp"))]
        let sut = await signIn(menu: [Fix.verifyTOTP, Fix.challengePush])
        await openTheSheet(sut)

        code(sut)?.submit("123456")
        await reach("the connection message") { code(sut)?.requestError == .network }
        #expect(sheet(sut)?.behind != nil)
        #expect(sheet(sut)?.isLocked == false)

        code(sut)?.submit("123456")
        await reach("the sign-in") { sut.step == .authenticated }
        #expect(sentCodes == ["123456", "123456"])
        #expect(store.delivered.map(\.accessToken) == ["totp"])
    }

    @Test func goingBackToTheList_andOpeningTheSheetAgain_stillChecksTheCode() async {
        client.scripted.verifyOtpResults = [.success(Credentials(accessToken: "totp"))]
        let sut = await signIn(menu: [Fix.verifyTOTP, Fix.challengePush])
        await openTheSheet(sut)

        code(sut)?.switchFactor()
        await reach("the list again") { list(sut) != nil }
        list(sut)?.select("totp")
        await reach("the sheet again") { code(sut) != nil }
        #expect(sentCodes.isEmpty, "opening and closing the sheet sends nothing")

        code(sut)?.submit("123456")
        await reach("the sign-in") { sut.step == .authenticated }
        #expect(sentCodes == ["123456"])
    }

    @Test func tooManyWrongCodes_endTheSignIn_onTheErrorScreen() async {
        client.scripted.verifyOtpResults = [
            .failure(Fix.terminal("access_denied", description: "too_many_wrong_otp_attempts"))
        ]
        let sut = await signIn(menu: [Fix.verifyTOTP, Fix.challengePush])
        await openTheSheet(sut)

        code(sut)?.submit("000000")
        await reach("the error screen") { if case .error = mfaStep(sut) { return true } else { return false } }
        guard case let .error(model)? = mfaStep(sut) else { Issue.record("no error screen"); return }
        #expect(model.error == .tooManyAttempts)
        #expect(store.delivered.isEmpty)
    }

    @Test func theOnlyWay_isAskedOnTheFullScreen_andARetryStillWorks() async {
        client.scripted.verifyOtpResults = [
            .failure(Fix.needs([Fix.verifyTOTP], subReason: "invalid_code")),
            .success(Credentials(accessToken: "totp"))
        ]
        let sut = await signIn(menu: [Fix.verifyTOTP])
        await reach("the code step") { code(sut) != nil }
        #expect(sheet(sut)?.behind == nil, "a menu of one has no list to rise over")
        #expect(code(sut)?.canSwitch == false)

        code(sut)?.submit("000000")
        await reach("the rejection") { code(sut)?.isCodeRejected == true }
        #expect(sheet(sut)?.behind == nil)

        code(sut)?.submit("123456")
        await reach("the sign-in") { sut.step == .authenticated }
        #expect(sentCodes == ["000000", "123456"])
    }
}
