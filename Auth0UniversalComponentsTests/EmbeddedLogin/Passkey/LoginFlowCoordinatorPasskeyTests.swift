@testable import Auth0UniversalComponents
import Foundation
import Testing

/// "Continue with passkey" on the first screen: when it shows, what a tap does, and what each answer leaves on screen.
@Suite
@MainActor
struct LoginFlowCoordinatorPasskeyTests {

    private typealias Pass = PasskeyFixtures

    private let sheet = ScriptedPasskeyAuthorizer()

    private func coordinator(
        offering options: [LoginOption] = [.emailOTP(connection: "db"), .passkey(connection: "db")],
        challenge: Result<PasskeyChallenge?, Error> = .success(PasskeyFixtures.challenge),
        verify: Result<AuthProgress, Error>? = .success(.authenticated),
        sheet: PasskeyAuthorizing? = nil,
        additionalStep: AdditionalStepProviding? = nil
    ) async -> (LoginFlowCoordinator, ScriptedAuthInteractor) {
        let interactor = ScriptedAuthInteractor(discover: .success(options))
        interactor.passkeyChallengeResults = [challenge]
        interactor.verifyPasskeyResult = verify
        let sut = LoginFlowCoordinator(interactor: interactor, additionalStep: additionalStep,
                                       passkeyAuthorizer: sheet ?? self.sheet)
        await sut.send(.start)
        return (sut, interactor)
    }

    private func passkeyRequests(_ interactor: ScriptedAuthInteractor) -> [String] {
        interactor.receivedRequests.map(\.name).filter { $0 != "discover" }
    }

    // MARK: When it shows

    @Test func anOfferedPasskey_showsTheButton() async {
        let (sut, _) = await coordinator()
        #expect(sut.passkey == PasskeySignIn(isAvailable: true))
        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(sut.channels == [.email], "the passkey isn't a way with its own screen")
    }

    @Test func noOffer_noButton() async {
        let (sut, _) = await coordinator(offering: [.emailOTP(connection: "db")])
        #expect(!sut.passkey.isAvailable)
    }

    @Test func noSheet_noButton() async {
        let interactor = ScriptedAuthInteractor(discover: .success([.emailOTP(connection: "db"),
                                                                     .passkey(connection: "db")]))
        let sut = LoginFlowCoordinator(interactor: interactor)
        await sut.send(.start)
        #expect(!sut.passkey.isAvailable)
    }

    // MARK: A tap

    @Test func aPickedPasskey_signsTheUserIn() async {
        let (sut, interactor) = await coordinator()
        await sut.send(.usePasskey)

        #expect(sut.step == .authenticated)
        #expect(sheet.requested == [Pass.challenge])
        #expect(passkeyRequests(interactor) == ["passkeyChallenge", "verifyPasskey"])
        #expect(interactor.receivedRequests.last == .verifyPasskey(Pass.assertion))
    }

    @Test func aClosedSheet_changesNothing() async {
        sheet.outcomes = [.cancelled]
        let (sut, interactor) = await coordinator()
        await sut.send(.usePasskey)

        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(sut.inputError == nil)
        #expect(sut.passkey == PasskeySignIn(isAvailable: true))
        #expect(passkeyRequests(interactor) == ["passkeyChallenge"], "nothing was sent")
    }

    @Test func aSheetThatCantRun_saysSoUnderTheButton() async {
        sheet.outcomes = [.failed]
        let (sut, _) = await coordinator()
        await sut.send(.usePasskey)

        #expect(sut.inputError == .passkeyFailed)
        #expect(sut.passkey.isAvailable, "the user can try again")
    }

    @Test(arguments: [AuthFailure.passkeyFailed, .passkeyConnectionLost, .tooManyAttempts])
    func whatTheServerSaid_isShownOnTheFirstScreen(failure: AuthFailure) async {
        let (sut, _) = await coordinator(verify: .failure(failure))
        await sut.send(.usePasskey)

        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(sut.inputError == failure)
        #expect(!sut.passkey.isInProgress)
    }

    @Test func noPasskeyOnOfferAnyMore_hidesTheButton() async {
        let (sut, _) = await coordinator(challenge: .success(nil))
        await sut.send(.usePasskey)

        #expect(sut.inputError == .passkeyUnavailable)
        #expect(!sut.passkey.isAvailable)
        #expect(sheet.requested.isEmpty)
    }

    @Test func anEndedSignIn_goesFullScreen_andTryAgainStartsOver() async {
        let (sut, interactor) = await coordinator(verify: .failure(Auth0EmbeddedAuthError.requestFailed(message: "x")))
        await sut.send(.usePasskey)
        guard case .failed = sut.step else { Issue.record("\(sut.step)"); return }

        await sut.send(.retry)
        #expect(interactor.receivedRequests.filter { $0 == .discover }.count == 2)
    }

    @Test func credentialsTheAppCouldntSave_goFullScreen_andTryAgainComesBack() async {
        let (sut, _) = await coordinator(verify: .failure(CredentialsNotSavedError()))
        await sut.send(.usePasskey)
        guard case .failed = sut.step else { Issue.record("\(sut.step)"); return }

        await sut.send(.retry)
        #expect(sut.step == .collectOTPIdentifier(.email))
    }

    @Test func aPasskeyThenMFA_handsOver() async {
        let provider = ScriptedAdditionalStepProvider()
        let (sut, _) = await coordinator(verify: .success(.additionalStepRequired(.sample())), additionalStep: provider)
        await sut.send(.usePasskey)

        #expect(sut.step == .additionalStep)
        #expect(provider.sessions.count == 1)
    }

    // MARK: While it's up

    @Test func whileTheSheetIsUp_onlyThePasskeySpins_andNothingElseRuns() async {
        sheet.holds = true
        let (sut, interactor) = await coordinator()
        let tap = Task { await sut.send(.usePasskey) }
        await sheet.untilShowing()

        #expect(sut.passkey.isInProgress)
        #expect(sut.isSubmitting)
        #expect(sut.goBack() == .ignored)
        await sut.send(.usePasskey)
        await sut.send(.submitIdentifier(.email("sarah.doe@atko.email")))
        #expect(sheet.requested.count == 1)
        #expect(!interactor.receivedRequests.contains { $0.name == "identify" })

        sheet.release()
        await tap.value
        #expect(sut.step == .authenticated)
        #expect(!sut.passkey.isInProgress)
    }

    @Test func theLoginGoingAway_closesTheSheet_andSignsNobodyIn() async {
        sheet.holds = true
        let (sut, interactor) = await coordinator()
        let tap = Task { await sut.send(.usePasskey) }
        await sheet.untilShowing()

        sut.cancelPasskey()
        await tap.value

        #expect(sheet.cancels == 1)
        #expect(sut.step == .collectOTPIdentifier(.email))
        #expect(!interactor.receivedRequests.contains { $0.name == "verifyPasskey" })
    }

    @Test func onAnotherWaysScreen_theTapIsIgnored() async {
        let (sut, interactor) = await coordinator(offering: [.emailOTP(connection: "db"), .phoneOTP(connection: "db"),
                                                             .passkey(connection: "db")])
        await sut.send(.chooseChannel(.phone))
        await sut.send(.usePasskey)

        #expect(passkeyRequests(interactor).isEmpty)
    }
}
