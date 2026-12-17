import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// A refusal of the account that the server keeps the sign-up open after (an Action's `validation_error`, a password in
/// a breach) comes on a new session, with a new menu: the passkey offered after it is the one that menu holds, never
/// the one the refusal spent. Over `SessionAwareEmbeddedAuthClient`, which ends the sign-up on any other failure.
extension SignupPasskeyFlowTests {

    private static let newChallenge = "Y2hhbGxlbmdlLTI"
    private static let actionText = "Use your work email."

    /// The server refused the account for `subReason`, and offers to confirm again with `passkey` (or none).
    private static func refused(_ subReason: String, password: Bool = false,
                                passkey: [String: Any]? = options(challenge: newChallenge),
                                text: String? = actionText) -> EmbeddedAuthError {
        Fixtures.needs([confirm(password: password, passkey: passkey)], subReason: subReason, customMessage: text)
    }

    // MARK: The passkey screen

    @Test func anActionsRefusalOfThePasskey_staysOnItsScreen_withTheNewOffer() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Self.refused("validation_error"))]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText))
        let step = try #require(passkeyStep(setup.sut.step))
        #expect(step.passkey?.challenge == Data("challenge-2".utf8), "the refusal's offer, not the spent one")
        #expect(setup.sut.lastMenu?.passkey?.challenge == Data("challenge-2".utf8))

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.map(\.challenge)
            == [Data("challenge-1".utf8), Data("challenge-2".utf8)])
    }

    @Test func anActionsRefusalOfThePasskey_withNoNewOffer_leavesOnlyTheSkip() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Self.refused("validation_error", passkey: nil))]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText), "the Action's word, kept")
        #expect(try #require(passkeyStep(setup.sut.step)).passkey == nil)
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.count == 1)
    }

    @Test func anActionsRefusalOfARequiredPasskey_withNoNewOffer_endsTheSignup() async throws {
        let setup = await toTheLastStep(password: nil, passkey: true)
        setup.script.confirmSignupPasskeyResults = [.failure(Self.refused("validation_error", passkey: nil))]

        await setup.sut.send(.createPasskey)

        guard case .failed(_, canRetry: false) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
    }

    @Test func anActionsRefusal_ofContinuingWithoutAPasskey_staysWithTheNewOffer() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Self.refused("validation_error"))]

        await setup.sut.send(.continueWithoutPasskey)

        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText))
        #expect(try #require(passkeyStep(setup.sut.step)).passkey?.challenge == Data("challenge-2".utf8))
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.map(\.challenge) == [Data("challenge-2".utf8)])
    }

    // MARK: Try again after a lost connection

    @Test func afterALostConnection_tryAgainReturnsToThePasskeyScreen_whenAnActionRefusesTheAccount() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Fixtures.network), .failure(Self.refused("validation_error"))]

        await setup.sut.send(.continueWithoutPasskey)
        guard case .failed(_, canRetry: true) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
        await setup.sut.send(.retry)

        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText))
        #expect(try #require(passkeyStep(setup.sut.step)).passkey?.challenge == Data("challenge-2".utf8),
                "the refusal's offer, to try again with")
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
    }

    @Test func afterTwoLostConnections_tryAgainStillReturnsToThePasskeyScreen() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Fixtures.network), .failure(Fixtures.network),
                                             .failure(Self.refused("validation_error"))]

        await setup.sut.send(.continueWithoutPasskey)
        await setup.sut.send(.retry)
        guard case .failed(_, canRetry: true) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
        await setup.sut.send(.retry)

        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText))
        #expect(passkeyStep(setup.sut.step) != nil)
    }

    @Test func afterALostConnection_tryAgainCreatesTheAccountWithNoPasskey() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Fixtures.network)]

        await setup.sut.send(.continueWithoutPasskey)
        await setup.sut.send(.retry)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.isEmpty)
    }

    @Test func afterALostConnection_tryAgainReturnsToThePasskeyScreen_notThePasswordScreenItCameFrom() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        setup.script.confirmSignupResults = [.failure(Fixtures.network), .failure(Self.refused("validation_error"))]

        await setup.sut.send(.continueWithoutPassword)
        #expect(passkeyStep(setup.sut.step) != nil)
        await setup.sut.send(.continueWithoutPasskey)
        await setup.sut.send(.retry)

        #expect(passwordStep(setup.sut.step) == nil)
        #expect(setup.sut.inputError == .rejectedByAction(serverText: Self.actionText))
        #expect(try #require(passkeyStep(setup.sut.step)).passkey?.challenge == Data("challenge-2".utf8))
    }

    // MARK: The password screen

    @Test(arguments: ["validation_error", "password_leaked"])
    func aRefusedPassword_thenContinuingWithoutOne_offersTheNewPasskey(subReason: String) async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        setup.script.confirmSignupResults = [.failure(Self.refused(subReason, password: true))]

        await setup.sut.send(.submitPassword(SignupHarness.goodPassword))

        #expect(passwordStep(setup.sut.step) != nil)
        #expect(setup.sut.lastMenu?.passkey?.challenge == Data("challenge-2".utf8), "the answer's menu, not the last")
        await setup.sut.send(.continueWithoutPassword)
        #expect(try #require(passkeyStep(setup.sut.step)).passkey?.challenge == Data("challenge-2".utf8))
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.map(\.challenge) == [Data("challenge-2".utf8)])
    }

    @Test func aRefusedPassword_withNoPasskeyOffered_continuesWithoutEither() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        setup.script.confirmSignupResults = [.failure(Self.refused("validation_error", password: true, passkey: nil))]

        await setup.sut.send(.submitPassword(SignupHarness.goodPassword))
        await setup.sut.send(.continueWithoutPassword)

        #expect(setup.sut.step == .authenticated, "no passkey screen for an offer the server took back")
        #expect(setup.script.confirmedPasswords == [SignupHarness.goodPassword, nil])
        #expect(setup.sheet.registrationsRequested.isEmpty)
    }
}

/// Where the password screen shows each failure, and which one empties its field. The screen only renders these.
@MainActor
@Suite struct SignupPasswordFeedbackTests {

    @Test func theAccountsRefusal_isShownAboveTheButton_andThePasswordsUnderTheField() {
        #expect(SignupFailure.invalidPassword.isAboutThePassword)
        #expect(SignupFailure.passwordInBreach.isAboutThePassword)
        #expect(SignupFailure.passwordRequired.isAboutThePassword)
        #expect(!SignupFailure.rejectedByAction(serverText: "Use your work email.").isAboutThePassword)
        #expect(!SignupFailure.rejectedByAction(serverText: nil).isAboutThePassword)
        #expect(!SignupFailure.denied(serverText: nil).isAboutThePassword)
    }

    @Test func onlyABreachedPassword_emptiesTheField() {
        #expect(SignupFailure.passwordInBreach.discardsTypedPassword)
        #expect(!SignupFailure.invalidPassword.discardsTypedPassword, "kept, to be changed")
        #expect(!SignupFailure.passwordRequired.discardsTypedPassword)
        #expect(!SignupFailure.rejectedByAction(serverText: nil).discardsTypedPassword)
    }

    @Test func theAnswersThatKeepThePasswordScreen() {
        #expect(SignupFailure.invalidPassword.keepsThePasswordScreen)
        #expect(SignupFailure.passwordInBreach.keepsThePasswordScreen)
        #expect(SignupFailure.rejectedByAction(serverText: nil).keepsThePasswordScreen)
        #expect(!SignupFailure.passwordLeaked.keepsThePasswordScreen)
        #expect(!SignupFailure.denied(serverText: nil).keepsThePasswordScreen)
    }

    @Test func aBreachOnThePasswordScreen_asksTheScreenToEmptyItsField() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [
            .failure(EmbeddedAuthFixtures.needs([SignupHarness.passwordRules], subReason: "password_leaked"))
        ]

        await harness.sut.send(.submitPassword(SignupHarness.goodPassword))

        #expect(harness.passwordStep != nil)
        #expect(harness.sut.inputError?.discardsTypedPassword == true)
    }
}

/// The password sent with the account request is kept only while no answer has come: every answer that ends the
/// sign-up drops it at once, and only a lost connection keeps it for "Try again".
@MainActor
@Suite struct SignupPendingPasswordTests {
    typealias Fixtures = EmbeddedAuthFixtures

    /// The server's answers that end the sign-up, by name.
    private static func ending(_ name: String) -> EmbeddedAuthError {
        switch name {
        case "breach": return Fixtures.terminal("access_denied", description: "password_leaked")
        case "denied": return Fixtures.terminal("access_denied", description: "denied", customMessage: "Not today.")
        case "rate limit": return Fixtures.rateLimited
        default: return Fixtures.needs([Fixtures.verifyTOTP])
        }
    }

    @Test(arguments: ["breach", "denied", "rate limit", "a second factor"])
    func anAnswerThatEndsTheSignup_dropsThePassword(_ answer: String) async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Self.ending(answer))]

        await #expect(throws: SignupFailure.self) {
            try await harness.sut.createAccount(password: SignupHarness.goodPassword)
        }

        #expect(harness.sut.pendingPassword == nil, "dropped by the answer, not by the screen that follows")
        #expect(!harness.sut.accountPending)
    }

    @Test func anAccountTheAppCantSave_dropsThePassword() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.delivered.failsToSave = true

        await #expect(throws: CredentialsNotSavedError.self) {
            try await harness.sut.createAccount(password: SignupHarness.goodPassword)
        }

        #expect(harness.sut.pendingPassword == nil)
        #expect(!harness.sut.accountPending)
    }

    @Test func aLostConnection_keepsThePassword_forTryAgain() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network)]

        await #expect(throws: (any Error).self) {
            try await harness.sut.createAccount(password: SignupHarness.goodPassword)
        }

        #expect(harness.sut.pendingPassword == SignupHarness.goodPassword)
        #expect(harness.sut.accountPending)
    }
}
