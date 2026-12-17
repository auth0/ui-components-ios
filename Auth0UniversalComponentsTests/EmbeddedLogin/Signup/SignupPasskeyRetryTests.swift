import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The passkey screen after the server's answer to a passkey, or none: a passkey it didn't take, a lost connection,
/// an ending answer, and the account created without a passkey after all.
extension SignupPasskeyFlowTests {

    @Test func aRejectedPasskey_tryAgain_answersTheNewOffer() async throws {
        let setup = await toTheLastStep(password: nil)
        let newOffer = Self.confirm(password: false, passkey: Self.options(challenge: "Y2hhbGxlbmdlLTI"))
        setup.script.confirmSignupPasskeyResults = [.failure(Self.rejected(next: [newOffer]))]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyNotCreated)
        #expect(passkeyStep(setup.sut.step)?.passkey?.challenge == Data("challenge-2".utf8))
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.sheet.registrationsRequested.map(\.challenge)
            == [Data("challenge-1".utf8), Data("challenge-2".utf8)])
    }

    @Test func aRejectedPasskey_withNoNewOffer_leavesOnlyTheSkip() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Self.rejected(next: [Self.confirm(password: false,
                                                                                               passkey: nil)]))]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyUnavailable)
        #expect(passkeyStep(setup.sut.step)?.passkey == nil)
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil])
    }

    @Test func aPasskeyTheSDKCantSend_keepsTheOffer() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(PasskeyFixtures.invalidInput)]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyNotCreated)
        #expect(passkeyStep(setup.sut.step)?.passkey?.challenge == Data("challenge-1".utf8))
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.step == .authenticated)
    }

    @Test func aLostConnection_takesThePasskeyAway_andTheSkipStillWorks() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.network)]

        await setup.sut.send(.createPasskey)

        #expect(setup.sut.inputError == .passkeyUnavailable)
        #expect(passkeyStep(setup.sut.step)?.passkey == nil, "the server may have spent the challenge")
        await setup.sut.send(.createPasskey)
        #expect(setup.sheet.registrationsRequested.count == 1, "never answered again")
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.sut.step == .authenticated)
    }

    /// The screen went away while the passkey was on its way: the cancelled request arrives as a network error.
    @Test func theScreenGoingAway_whileThePasskeyIsSent_leavesThePasskeyGone_andDeliversNothing() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.network)]
        setup.harness.gate.holds = [.confirm]
        let tap = Task { await setup.sut.send(.createPasskey) }
        await setup.harness.gate.untilHolding()

        tap.cancel()
        setup.harness.gate.release()
        await tap.value

        #expect(passkeyStep(setup.sut.step)?.passkey == nil, "a screen that comes back never offers it again")
        #expect(!setup.sut.isSubmitting)
        #expect(setup.harness.delivered.credentials.isEmpty)
        #expect(setup.sheet.registrationsRequested.count == 1)
    }

    @Test func theBenefits_nameThisPlatformsUnlock() {
        #if os(visionOS)
        #expect(SignupPasskeyBenefit.deviceUnlock == "Optic ID")
        #elseif os(macOS)
        #expect(SignupPasskeyBenefit.deviceUnlock == "Touch ID or your Mac's password")
        #else
        #expect(SignupPasskeyBenefit.deviceUnlock == "Face ID, Touch ID or your passcode")
        #endif
        #expect(SignupPasskeyBenefit.standard[0].detail == "Use \(SignupPasskeyBenefit.deviceUnlock) to log in.")
    }

    @Test func aRequiredPasskey_hasNoWayAround() async throws {
        let setup = await toTheLastStep(password: nil, passkey: true)

        #expect(passkeyStep(setup.sut.step)?.isRequired == true)
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.script.confirmedPasswords.isEmpty)
    }

    @Test func aRequiredPasskey_aLostConnection_endsTheSignup() async throws {
        let setup = await toTheLastStep(password: nil, passkey: true)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.network)]

        await setup.sut.send(.createPasskey)

        guard case .failed(_, canRetry: false) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
    }

    @Test func anEndingAnswer_endsTheSignup() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.terminal("access_denied",
                                                                              description: "denied"))]

        await setup.sut.send(.createPasskey)

        guard case .failed(_, canRetry: false) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
    }

    @Test func aSecondFactorAfterThePasskey_endsTheSignup_asForAPassword() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.needs([Fixtures.verifyTOTP]))]

        await setup.sut.send(.createPasskey)

        guard case .failed(_, canRetry: false) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }
        #expect(setup.harness.delivered.credentials.isEmpty)
    }

    @Test func continueWithoutPasskey_aLostConnection_tryAgain_createsTheAccount() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Fixtures.network), .success(Credentials())]

        await setup.sut.send(.continueWithoutPasskey)
        guard case .failed(_, canRetry: true) = setup.sut.step else { Issue.record("\(setup.sut.step)"); return }

        await setup.sut.send(.retry)

        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil, nil])
        #expect(setup.script.confirmedPasskeys.isEmpty)
    }

    @Test func continueWithoutPasskey_thePasswordTurnsOutRequired_asksForIt() async throws {
        let setup = await toTheLastStep(password: nil)
        setup.script.confirmSignupResults = [.failure(Fixtures.needs([Self.confirm(password: false)],
                                                                    subReason: "password_required"))]

        await setup.sut.send(.continueWithoutPasskey)

        let step = try #require(passwordStep(setup.sut.step))
        #expect(step.isRequired)
        #expect(setup.sut.inputError == .passwordRequired)
        await setup.sut.send(.submitPassword("sunrise42"))
        #expect(setup.sut.step == .authenticated)
    }

    @Test func scenario21_aLostConnection_thenBack_neverOffersTheSpentChallengeAgain() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        await setup.sut.send(.continueWithoutPassword)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.network)]
        await setup.sut.send(.createPasskey)
        #expect(setup.sut.inputError == .passkeyUnavailable)

        #expect(setup.sut.goBack() == .movedBack)
        await setup.sut.send(.continueWithoutPassword)

        #expect(passkeyStep(setup.sut.step) == nil, "no passkey screen for a challenge that may be spent")
        #expect(setup.sheet.registrationsRequested.count == 1)
        #expect(setup.sut.step == .authenticated)
        #expect(setup.script.confirmedPasswords == [nil])
    }

    @Test func aPasswordRequiredAnswerToAPasskey_asksForThePassword() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        await setup.sut.send(.continueWithoutPassword)
        setup.script.confirmSignupPasskeyResults = [.failure(Fixtures.needs([Self.confirm(password: true)],
                                                                           subReason: "password_required"))]

        await setup.sut.send(.createPasskey)

        let step = try #require(passwordStep(setup.sut.step))
        #expect(step.isRequired)
        #expect(setup.sut.inputError == .passwordRequired)
        await setup.sut.send(.submitPassword("sunrise42"))
        #expect(setup.sut.step == .authenticated)
    }

    @Test func anOptionalPassword_andARequiredPasskey_theSkipLeadsToAPasskeyThatCantBeSkipped() async throws {
        let setup = await toTheLastStep(password: false, passkey: true)

        await setup.sut.send(.continueWithoutPassword)

        #expect(passkeyStep(setup.sut.step)?.isRequired == true)
        await setup.sut.send(.continueWithoutPasskey)
        #expect(setup.script.confirmedPasswords.isEmpty)
    }

    @Test func anOptionalPassword_aRequiredPasskey_andNoOffer_isUnavailable() async throws {
        let setup = await toTheLastStep(password: false, passkey: true, confirm: Self.confirm(password: true,
                                                                                               passkey: nil))

        await setup.sut.send(.continueWithoutPassword)

        #expect(setup.sut.step == .unavailable)
        #expect(setup.script.confirmedPasswords.isEmpty)
    }

    @Test func scenario21_skipThenAPasswordTurnsOutRequired_returnsToThePasswordRequired() async throws {
        let setup = await toTheLastStep(password: false, passkey: false)
        await setup.sut.send(.continueWithoutPassword)
        setup.script.confirmSignupResults = [.failure(Fixtures.needs([Self.confirm(password: true)],
                                                                    subReason: "password_required"))]

        await setup.sut.send(.continueWithoutPasskey)

        #expect(passwordStep(setup.sut.step)?.isRequired == true)
    }
}
