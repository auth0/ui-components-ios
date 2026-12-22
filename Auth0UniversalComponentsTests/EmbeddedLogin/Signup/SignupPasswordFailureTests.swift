import Auth0
import Testing
@testable import Auth0UniversalComponents

/// What the server can say about the password, and what the sign-up does: a rejection stays on the password screen; a
/// breached password stays there when the server keeps the sign-up open, and ends it when the server does; a lost
/// connection resends the same password on "Try again", and the answer to that lands where the first one would.
@MainActor
@Suite struct SignupPasswordFailureTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let password = SignupHarness.goodPassword
    private let rules = SignupHarness.passwordRules

    private func expectEnded(_ harness: SignupHarness, saying message: Auth0Text? = nil) {
        guard case let .failed(shown, canRetry) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(!canRetry)
        if let message { #expect(shown == message) }
        #expect(harness.sut.pendingPassword == nil, "nothing of the password is kept")
    }

    // MARK: Stays on the password screen

    @Test func aRejectedPassword_staysOnItsScreen_andAnotherOneCreatesTheAccount() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([rules],
                                                                                subReason: "invalid_password"))]

        await harness.sut.send(.submitPassword("password1"))

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.inputError == .invalidPassword)
        #expect(harness.sut.inputError?.message(for: .email) == "This password isn't allowed. Choose a different one.")
        #expect(harness.sut.pendingPassword == nil)
        #expect(!harness.sut.accountPending)

        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == ["password1", password])
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    /// Auth0.swift 4.0.0-beta.6 keeps the sign-up open when a password is in a breach: another one can be sent.
    @Test func aPasswordFoundInABreach_whenTheServerKeepsTheSignupOpen_staysOnItsScreen() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([rules],
                                                                                subReason: "password_leaked"))]

        await harness.sut.send(.submitPassword("password1"))

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.inputError == .passwordInBreach)
        #expect(harness.sut.inputError?.message(for: .email)
                == "This password appeared in a data breach and can't be used. Choose a different one.")

        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.step == .authenticated)
    }

    /// A pre-registration Action refusing the data keeps the sign-up open too, instead of ending it.
    @Test func anActionThatRefusesTheData_staysOnThePasswordScreen() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([rules],
                                                                                subReason: "validation_error"))]

        await harness.sut.send(.submitPassword(password))

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.inputError == .rejectedByAction(serverText: nil))
        #expect(harness.sut.pendingPassword == nil)
    }

    @Test func anOptionalPasswordLeftOut_thatTheAccountNeeds_makesItRequired() async throws {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([rules],
                                                                                subReason: "password_required"))]

        await harness.sut.send(.continueWithoutPassword)

        let step = try #require(harness.passwordStep)
        #expect(step.isRequired, "no way on without one any more")
        #expect(harness.sut.inputError == .passwordRequired)
        await harness.sut.send(.continueWithoutPassword)
        #expect(harness.confirmedPasswords == [nil], "not left out again")

        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
    }

    @Test func aConfirmationWithoutRules_thatNeedsAPassword_asksForOne() async throws {
        let harness = SignupHarness()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([Fixtures.confirmSignup],
                                                                                subReason: "password_required"))]
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))

        let step = try #require(harness.passwordStep)
        #expect(step.isRequired)
        #expect(step.rules.rules.isEmpty, "the server sent no rules to show")
        await harness.sut.send(.submitPassword("anything"))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [nil, "anything"])
    }

    @Test func aPasswordTheConnectionDoesntTake_isLeftOut_once() async {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([rules],
                                                                                subReason: "password_not_accepted"))]

        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password, nil])
    }

    @Test func aPasswordTheConnectionDoesntTake_twice_endsTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        let notAccepted = Fixtures.needs([rules], subReason: "password_not_accepted")
        harness.client.scripted.confirmSignupResults = [.failure(notAccepted), .failure(notAccepted)]

        await harness.sut.send(.submitPassword(password))

        expectEnded(harness)
        #expect(harness.confirmedPasswords == [password, nil])
    }

    @Test func aResendWithoutThePassword_thatTheAccountNeeds_makesItRequired() async throws {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        harness.client.scripted.confirmSignupResults = [
            .failure(Fixtures.needs([rules], subReason: "password_not_accepted")),
            .failure(Fixtures.needs([rules], subReason: "password_required"))
        ]

        await harness.sut.send(.submitPassword(password))

        #expect(try #require(harness.passwordStep).isRequired, "the two answers disagree: the last one counts")
        #expect(harness.sut.inputError == .passwordRequired)
        #expect(harness.confirmedPasswords == [password, nil])
    }

    @Test func aLostConnection_onTheResendWithoutThePassword_tryAgainResendsWithout() async {
        let harness = await SignupHarness.onThePasswordScreen(required: true)
        harness.client.scripted.confirmSignupResults = [
            .failure(Fixtures.needs([rules], subReason: "password_not_accepted")),
            .failure(Fixtures.network)
        ]
        await harness.sut.send(.submitPassword(password))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password, nil, nil], "what was last sent, sent again")
        #expect(!harness.sut.accountPending)
    }

    @Test func anEmptyPassword_isNeverSentAsOne() async {
        let required = await SignupHarness.onThePasswordScreen(required: true)
        await required.sut.send(.submitPassword(""))
        #expect(!required.client.calls.contains(.confirmSignup), "a required password can't be empty")

        let optional = await SignupHarness.onThePasswordScreen(required: false)
        await optional.sut.send(.submitPassword(""))
        #expect(optional.confirmedPasswords == [nil], "empty is no password")
    }

    // MARK: Ends the sign-up

    @Test func aBreachedPassword_endsTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [
            .failure(Fixtures.terminal("access_denied", description: "password_leaked"))
        ]

        await harness.sut.send(.submitPassword(password))

        expectEnded(harness, saying: SignupFailure.passwordLeaked.message(for: .email))
        #expect(harness.delivered.credentials.isEmpty)
    }

    @Test func aRefusal_endsTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.terminal("access_denied",
                                                                                   description: "denied"))]
        await harness.sut.send(.submitPassword(password))
        expectEnded(harness, saying: SignupFailure.denied(serverText: nil).message(for: .email))
    }

    @Test func aRateLimit_endsTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.rateLimited)]
        await harness.sut.send(.submitPassword(password))
        expectEnded(harness, saying: SignupFailure.tooManyAttempts.message(for: .email))
    }

    @Test func aSecondFactorAfterTheAccount_endsTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([Fixtures.verifyTOTP]))]
        await harness.sut.send(.submitPassword(password))
        expectEnded(harness, saying: SignupFailure.ended.message(for: .email))
    }

    @Test func credentialsTheAppCantSave_endTheSignup() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.delivered.failsToSave = true
        await harness.sut.send(.submitPassword(password))
        expectEnded(harness)
        #expect(harness.delivered.credentialsAtAccountCreated.isEmpty)
    }

    // MARK: A lost connection

    @Test func aLostConnection_thenTryAgain_sendsTheSamePasswordAgain() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network)]

        await harness.sut.send(.submitPassword(password))

        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.sut.pendingPassword == password, "kept only for Try again")

        await harness.sut.send(.retry)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password, password], "not typed again")
        #expect(harness.sut.pendingPassword == nil)
        #expect(harness.delivered.credentials.count == 1)
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func aLostConnection_thenARejectionOnTryAgain_comesBackToThePasswordScreen() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network),
                                                        .failure(Fixtures.needs([rules],
                                                                                subReason: "invalid_password"))]
        await harness.sut.send(.submitPassword(password))

        await harness.sut.send(.retry)

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.inputError == .invalidPassword)
        #expect(harness.sut.pendingPassword == nil)
    }

    @Test func aLostConnection_thenABreachOnTryAgain_comesBackToThePasswordScreen() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network),
                                                        .failure(Fixtures.needs([rules],
                                                                                subReason: "password_leaked"))]
        await harness.sut.send(.submitPassword(password))

        await harness.sut.send(.retry)

        #expect(harness.passwordStep != nil, "not left on the loading screen")
        #expect(harness.sut.inputError == .passwordInBreach)
        #expect(harness.sut.pendingPassword == nil)
        #expect(!harness.sut.accountPending)
        #expect(!harness.sut.isSubmitting)

        await harness.sut.send(.submitPassword("moonrise77"))

        #expect(harness.sut.step == .authenticated, "the server kept the sign-up open")
        #expect(harness.confirmedPasswords == [password, password, "moonrise77"])
    }

    @Test func aLostConnection_thenAnActionsRefusalOnTryAgain_comesBackToThePasswordScreen() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [
            .failure(Fixtures.network),
            .failure(Fixtures.needs([rules], subReason: "validation_error", customMessage: "Use your work email."))
        ]
        await harness.sut.send(.submitPassword(password))

        await harness.sut.send(.retry)

        #expect(harness.passwordStep != nil, "the server keeps the sign-up open: no Start over")
        #expect(harness.sut.inputError == .rejectedByAction(serverText: "Use your work email."))
        #expect(harness.sut.pendingPassword == nil)

        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.step == .authenticated)
    }

    @Test func aLostConnection_thenLeaving_forgetsThePassword() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network)]
        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.goBack() == .exitFlow)

        #expect(harness.sut.pendingPassword == nil)
        #expect(harness.sut.passwordStep == nil)
    }

    @Test func aScreenThatGoesAway_whileTheAccountIsCreated_resumesOnTryAgain() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.gate.holds = [.confirm]

        let request = Task { await harness.sut.send(.submitPassword(password)) }
        await harness.gate.untilHolding()
        request.cancel()
        harness.gate.release()
        await request.value

        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(harness.delivered.credentials.isEmpty, "a screen that is gone gets no credentials")

        await harness.sut.send(.retry)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords.last == password)
        #expect(harness.delivered.credentials.count == 1)
    }
}
