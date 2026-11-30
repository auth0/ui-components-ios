import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The app is told, once, when sign-up creates an account, so it can say "Account created" on its next screen. Not
/// when the server signed an existing user in, and not when the app didn't take the credentials.
@MainActor
@Suite struct SignupAccountCreatedTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone

    private func opened(_ pair: SignupHarness.Pair) async -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        await harness.sut.send(.start)
        return harness
    }

    private func expectToldOnce(_ harness: SignupHarness) {
        #expect(harness.sut.step == .authenticated)
        // One notice, and the credentials were already with the app when it came.
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    // MARK: An account is created

    @Test func aNewEmailAccount_tellsTheApp_onceItHasTheCredentials() async {
        let harness = SignupHarness()
        await harness.onTheCodeScreen()

        await harness.sut.send(.submitCode("123456"))

        expectToldOnce(harness)
    }

    @Test func aNewPhoneAccount_tellsTheApp_too() async {
        let harness = SignupHarness(kind: .phone)
        let challenge = Fixtures.challengePhone(masked: SignupHarness.maskedPhone, methods: ["text"])
        let script = harness.client.scripted
        script.identifyResults = [Fixtures.needs([challenge, Fixtures.identifyPhone])]
        script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, challenge, Fixtures.identifyPhone])]
        await harness.onTheCodeScreen(phone)

        await harness.sut.send(.submitCode("123456"))

        expectToldOnce(harness)
    }

    @Test func theFormWithBothIdentifiers_tellsTheApp_afterTheLastCode() async {
        let harness = await opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        expectToldOnce(harness)
    }

    @Test func skipForNow_onTheOptionalPhonesCode_tellsTheApp() async {
        let harness = await opened(.emailRequiredPhoneOptional)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.skip)

        expectToldOnce(harness)
    }

    @Test func goingOnWithoutTheOptionalPhone_afterAFailure_tellsTheApp() async {
        let harness = await opened(.emailRequiredPhoneOptional)
        harness.client.scripted.identifyResults[1] = Fixtures.network
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.sut.canBypassFailure)

        await harness.sut.send(.skip)

        expectToldOnce(harness)
    }

    @Test func tryAgain_afterTheAccountRequestWasLost_tellsTheAppOnce() async {
        let harness = SignupHarness()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network)]
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)

        await harness.sut.send(.retry)

        expectToldOnce(harness)
    }

    // MARK: No account is created

    /// The server signed an existing user in at the code: nothing was created, so the app isn't told it was.
    @Test func anExistingAccount_doesNotTellTheApp() async {
        let harness = SignupHarness()
        harness.client.scripted.verifyOtpResults = [.success(Credentials())]
        await harness.onTheCodeScreen()

        await harness.sut.send(.submitCode("123456"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.count == 1)
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    @Test func anExistingAccount_atTheFormsFirstCode_doesNotTellTheApp() async {
        let harness = await opened(.bothRequired)
        harness.client.scripted.verifyOtpResults = [.success(Credentials())]
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.count == 1)
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    @Test func whenTheAppCantTakeTheCredentials_itIsNotToldAnAccountWasCreated() async {
        let harness = SignupHarness()
        harness.delivered.failsToSave = true
        await harness.onTheCodeScreen()

        await harness.sut.send(.submitCode("123456"))

        guard case .failed = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    @Test func aRequestCancelledWhileTheAccountIsCreated_doesNotTellTheApp() async {
        let harness = SignupHarness()
        await harness.onTheCodeScreen()
        harness.gate.holds = [.confirm]

        let request = Task { await harness.sut.send(.submitCode("123456")) }
        await harness.gate.untilHolding()
        request.cancel()
        harness.gate.release()
        await request.value

        #expect(harness.delivered.credentials.isEmpty)
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    // MARK: The hand-over

    @Test func aHandOverWithNoListener_isFine() throws {
        let sut = CredentialsHandOver { _ in }
        try sut.deliver(credentials: Credentials())
        sut.accountCreated()
    }

    /// The login's sign-up has its own hand-over, which tells the login's, and so the app's latest closure.
    @Test func aChainedHandOver_reachesTheOuterListener() {
        var told = 0
        let outer = CredentialsHandOver { _ in }
        outer.onAccountCreated = { told += 1 }
        let inner = CredentialsHandOver({ try outer.deliver(credentials: $0) }, deliversOnce: true)
        inner.onAccountCreated = { outer.accountCreated() }

        inner.accountCreated()

        #expect(told == 1)
    }
}
