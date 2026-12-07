@testable import Auth0UniversalComponents
import Foundation
import Testing

/// A passkey try that something else interrupts: the login going away at each await, and an additional step left with
/// Back while its request is still on the wire.
@Suite
@MainActor
struct LoginFlowCoordinatorPasskeyCancelTests {

    private typealias Pass = PasskeyFixtures

    private let sheet = ScriptedPasskeyAuthorizer()

    private func coordinator(
        verify: Result<AuthProgress, Error>? = .success(.authenticated), additionalStep: AdditionalStepProviding? = nil
    ) async -> (LoginFlowCoordinator, ScriptedAuthInteractor) {
        let interactor = ScriptedAuthInteractor(discover: .success([.emailOTP(connection: "db"),
                                                                    .passkey(connection: "db")]))
        interactor.passkeyChallengeResults = [.success(Pass.challenge)]
        interactor.verifyPasskeyResult = verify
        let sut = LoginFlowCoordinator(interactor: interactor, additionalStep: additionalStep, passkeyAuthorizer: sheet)
        await sut.send(.start)
        return (sut, interactor)
    }

    private func count(_ name: String, in interactor: ScriptedAuthInteractor) -> Int {
        interactor.receivedRequests.filter { $0.name == name }.count
    }

    // MARK: The login going away

    @Test func goingAwayWhileTheChallengeIsFetched_showsNoSheet_andSendsNothing() async {
        let (sut, interactor) = await coordinator()
        interactor.held = [.passkeyChallenge]
        let tap = Task { await sut.send(.usePasskey) }
        await interactor.waitUntilHeld(.passkeyChallenge)

        sut.cancelPasskey()
        interactor.release(.passkeyChallenge)
        await tap.value

        #expect(sheet.requested.isEmpty, "no sheet over a login that's gone")
        #expect(count("verifyPasskey", in: interactor) == 0)
        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(sut.inputError == nil)
        #expect(!sut.passkey.isInProgress && !sut.isSubmitting)
    }

    @Test func goingAwayWhileTheSheetAnswers_sendsNothing() async {
        sheet.holds = true
        let (sut, interactor) = await coordinator()
        let tap = Task { await sut.send(.usePasskey) }
        await sheet.untilShowing()

        sheet.release()            // the passkey is on its way back...
        sut.cancelPasskey()        // ...and the login goes before it arrives
        await tap.value

        #expect(count("verifyPasskey", in: interactor) == 0, "nobody is signed in after the login went away")
        #expect(sut.step == .collectOTPIdentifier(.email))
    }

    @Test func aNewTapAfterTheLoginCameBack_isNotCancelled() async {
        let (sut, _) = await coordinator()
        sut.cancelPasskey()

        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
    }

    // MARK: Nothing changes on a cancel

    @Test func aClosedSheet_leavesTheErrorThatWasOnScreen() async {
        sheet.outcomes = [.failed, .cancelled]
        let (sut, _) = await coordinator()
        await sut.send(.usePasskey)
        #expect(sut.inputError == .passkeyFailed)

        await sut.send(.usePasskey)

        #expect(sut.inputError == .passkeyFailed)
    }

    // MARK: An additional step left with Back

    /// Back on the first screen, from an MFA step whose request is still in flight.
    private struct BackFromMfa {
        let sut: LoginFlowCoordinator
        let interactor: ScriptedAuthInteractor
        let mfa: ScriptedAdditionalStepSession
    }

    /// The passkey leads to MFA, whose request is still in flight when the user goes Back.
    private func backFromAnMfaStepWithARequestInFlight() async -> BackFromMfa {
        let provider = ScriptedAdditionalStepProvider()
        let (sut, interactor) = await coordinator(verify: .success(.additionalStepRequired(.sample())),
                                                  additionalStep: provider)
        await sut.send(.usePasskey)
        #expect(sut.step == .additionalStep)
        let mfa = provider.last
        mfa.holdsCancel = true
        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .collectOTPIdentifier(.email))
        interactor.verifyPasskeyResult = .success(.authenticated)
        return BackFromMfa(sut: sut, interactor: interactor, mfa: mfa)
    }

    @Test func afterBackFromMfa_thePasskeyWaitsForItsRequest_thenAsks() async {
        let back = await backFromAnMfaStepWithARequestInFlight()
        let (sut, interactor, mfa) = (back.sut, back.interactor, back.mfa)

        let tap = Task { await sut.send(.usePasskey) }
        while mfa.log.last != "cancelAndWait" { await Task.yield() }
        #expect(count("passkeyChallenge", in: interactor) == 1, "nothing new while the old request is on the wire")
        #expect(sheet.requested.count == 1)

        mfa.releaseCancel()
        await tap.value

        #expect(mfa.log.suffix(2) == ["cancel", "cancelAndWait"])
        #expect(count("passkeyChallenge", in: interactor) == 2)
        #expect(sheet.requested.count == 2)
        #expect(sut.step == .authenticated)
    }

    @Test func afterBackFromMfa_aLateApproval_signsTheUserIn_andThePasskeyIsntTried() async {
        let back = await backFromAnMfaStepWithARequestInFlight()
        let (sut, interactor, mfa) = (back.sut, back.interactor, back.mfa)

        let tap = Task { await sut.send(.usePasskey) }
        while mfa.log.last != "cancelAndWait" { await Task.yield() }
        mfa.finish(.completed)     // the approval that was being stored lands
        mfa.releaseCancel()
        await tap.value

        #expect(sut.step == .authenticated)
        #expect(count("passkeyChallenge", in: interactor) == 1, "no second sign-in")
        #expect(sheet.requested.count == 1)
    }
}
