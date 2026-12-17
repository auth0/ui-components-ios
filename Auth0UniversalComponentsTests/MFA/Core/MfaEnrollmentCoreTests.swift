@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// What the Core does for a factor that sets something up: the menu is a list even with one row, the factor rises on a
/// sheet over that list, and the list is where dismissing it goes back to. The Core still knows no factor by name.
@Suite
@MainActor
struct MfaEnrollmentCoreTests {

    private let setup = ScriptedFactor(.alpha, rank: 10, enrollment: true, presentation: .sheet)
    private let check = ScriptedFactor(.beta, rank: 20)
    /// A check that rises on a sheet, like the recovery code: it has a sheet to show, and may have no list behind it.
    private let sheetCheck = ScriptedFactor("sheetcheck", rank: 30, presentation: .sheet)
    private let committer = FakeCommitter()
    private let finish = FinishLog()
    private let setupOffer = scriptedOffer("alpha:0", factor: .alpha, label: nil)
    private let checkOffer = scriptedOffer("beta:0", factor: .beta, label: "Beta")
    private let sheetCheckOffer = scriptedOffer("sheetcheck:0", factor: "sheetcheck", label: "Sheet")

    private func controller(_ offers: [MfaFactorOffer]) -> MfaController {
        MfaController(initialOffers: offers, registry: MfaFactorRegistry([setup, check, sheetCheck]),
                      committer: committer,
                      onFinish: { [finish] in finish.record($0) })
    }

    private func list(_ sut: MfaController) -> AuthenticatorListModel? {
        if case let .authenticatorList(model) = sut.step { return model }
        return nil
    }

    private func factorStep(_ sut: MfaController) -> MfaFactorStep? {
        if case let .factor(step) = sut.step { return step }
        return nil
    }

    // MARK: The menu

    @Test func aMenuToSetUpOneFactor_isStillAList_andStartsNothing() {
        let sut = controller([setupOffer])
        sut.start()

        let model = list(sut)
        #expect(model?.rows.map(\.id) == ["alpha:0"])
        #expect(model?.header == .enroll)
        #expect(setup.sessions.isEmpty, "nothing is asked of the user before they choose")
    }

    @Test func aMenuToCheckOneFactor_isStillSkipped() {
        let sut = controller([checkOffer])
        sut.start()

        #expect(check.sessions.count == 1)
        #expect(list(sut) == nil)
    }

    @Test func theEnrollHeader_hasItsOwnWords() {
        let words = MfaMessages.default.authenticatorList.headers.enroll

        #expect(words.title == "Add a way to verify it’s you")
        #expect(words.description == "You’ll use this when signing in or making sensitive changes.")
    }

    @Test func aRowThatAsksForSetUp_carriesItsWord_andARowThatChecksDoesNot() {
        let both = MfaFactorRegistry([setup, check])
        let withAction = AuthenticatorListModel.Row(id: "a", factor: .alpha, title: "Phone", actionTitle: "Set up")
        let without = AuthenticatorListModel.Row(id: "b", factor: .beta, title: "Push")

        #expect(withAction.actionTitle == "Set up")
        #expect(without.actionTitle == nil, "a challenge row keeps its chevron")
        #expect(both.isEnrollment(setupOffer))
    }

    // MARK: The sheet

    @Test func choosingTheRow_raisesTheFactorOverTheList() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()

        let step = factorStep(sut)
        #expect(step?.behind?.rows.map(\.id) == ["alpha:0"], "the list stays behind the sheet")
        #expect(step?.behind?.header == .enroll)
        #expect(step?.isLocked == false)
        #expect(step?.isTall == false, "a sheet is half the screen unless its factor asks for more")
    }

    /// Only the height changed: the host must still be told, or a sheet keeps the last step's size.
    @Test func aStepThatOnlyChangesItsHeight_isAnotherStep() {
        let model = PhoneEnrollmentModel()
        let half = MfaFactorStep(factor: .phoneEnrollment, model: model, round: 1, sessionToken: 1)
        let tall = MfaFactorStep(factor: .phoneEnrollment, model: model, round: 1, sessionToken: 1, isTall: true)

        #expect(half != tall)
        #expect(tall == MfaFactorStep(factor: .phoneEnrollment, model: model, round: 1, sessionToken: 1, isTall: true))
    }

    @Test func aFactorThatFillsTheScreen_hasNoListBehindIt() {
        let sut = controller([checkOffer])
        sut.start()
        check.last.becomeReady()

        #expect(factorStep(sut)?.behind == nil)
    }

    @Test func whileARequestRuns_theSheetIsLocked() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.busy = true
        setup.last.becomeReady()

        #expect(factorStep(sut)?.isLocked == true)
    }

    @Test func dismissingTheSheet_goesBackToTheList_andTheRowCanBeChosenAgain() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()

        factorStep(sut)?.dismiss()

        #expect(list(sut)?.rows.map(\.id) == ["alpha:0"])
        #expect(setup.last.log.contains("deactivate"))
        list(sut)?.select("alpha:0")
        #expect(setup.sessions.count == 2, "a new session, not the old one")
    }

    @Test func theSheetsCloseButton_andItsDragDown_dothesame() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()
        guard case let model as ScriptedModel = factorStep(sut)?.model else { Issue.record("no model"); return }

        model.switchFactor()

        #expect(list(sut) != nil)
    }

    @Test func anIdleSheetFactorWithNoListToGoBackTo_fillsTheScreen() {
        let sut = controller([sheetCheckOffer])
        sut.start()
        sheetCheck.busy = false
        sheetCheck.last.becomeReady()
        guard case let model as ScriptedModel = factorStep(sut)?.model else { Issue.record("no model"); return }

        let step = factorStep(sut)
        #expect(step?.behind == nil, "a sheet with nothing behind it would close onto nothing")
        #expect(step?.isLocked == false)
        step?.dismiss()
        model.switchFactor()
        #expect(factorStep(sut) != nil, "neither a dismissal nor a switch leaves the factor")
        #expect(sheetCheck.last.log.contains("deactivate") == false)
    }

    @Test func aBusySheetFactorWithNoListToGoBackTo_keepsItsSheet_andStaysLocked() {
        let sut = controller([sheetCheckOffer])
        sut.start()
        sheetCheck.busy = true
        sheetCheck.last.becomeReady()
        guard case let model as ScriptedModel = factorStep(sut)?.model else { Issue.record("no model"); return }

        let step = factorStep(sut)
        #expect(step?.behind != nil, "a locked sheet can't be swiped away, so it keeps its sheet (the recovery code)")
        #expect(step?.isLocked == true, "a busy factor stays locked")
        step?.dismiss()
        model.switchFactor()
        #expect(factorStep(sut) != nil, "neither a dismissal nor a switch leaves the factor")
        #expect(sheetCheck.last.log.contains("deactivate") == false)
    }

    @Test func aSheetThatFollowsAnEnrollmentList_risesOverThatList_andDismissesToTheNewOne() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()
        setup.last.askForMenu([sheetCheckOffer, checkOffer])
        #expect(list(sut)?.header == .challengeAdditional)

        list(sut)?.select("sheetcheck:0")
        sheetCheck.last.becomeReady()

        let step = factorStep(sut)
        #expect(step?.behind?.header == .enroll, "the screen behind doesn't change between the steps")
        #expect(step?.behind?.rows.map(\.id) == ["alpha:0"])
        step?.dismiss()
        #expect(list(sut)?.header == .challengeAdditional)
        #expect(list(sut)?.rows.map(\.id) == ["beta:0", "sheetcheck:0"])
    }

    @Test func aLateDismissalFromAnEarlierSheet_doesNotMoveTheOneRunningNow() {
        let sut = controller([setupOffer])
        sut.start()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()
        let first = factorStep(sut)
        first?.dismiss()
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()
        #expect(setup.sessions.count == 2)

        first?.dismiss()

        #expect(factorStep(sut) != nil, "the second sheet stays")
        #expect(setup.last.log.contains("deactivate") == false)
    }

    @Test func aMenuWithEvenOneCheck_isAListOfChecks() {
        let sut = controller([setupOffer, checkOffer])
        sut.start()

        #expect(list(sut)?.header == .challenge)
        #expect(list(sut)?.rows.count == 2)
    }

    @Test func aMenuOfOnlySetUps_isTheEnrollList() {
        let sut = controller([setupOffer, scriptedOffer("alpha:1", factor: .alpha, label: nil)])
        sut.start()

        #expect(list(sut)?.header == .enroll)
    }

    @Test func theListIsTheSameScreenBeforeAndAfterTheSheetOpens() {
        let sut = controller([setupOffer])
        sut.start()
        let before = sut.step.identity
        list(sut)?.select("alpha:0")
        setup.last.becomeReady()

        #expect(sut.step.identity == before, "the host must not rebuild the list under the sheet")
    }

    // MARK: The reducer

    @Test func theReducer_listsASingleEnrollmentOffer_andCanGoBackToIt() {
        let registry = MfaFactorRegistry([setup, check])
        var (state, _) = MfaFlowReducer.reduce(MfaFlowState(), .menu([setupOffer], token: 0), registry: registry)
        #expect(state.phase == .choosing)
        #expect(state.canSwitch)

        (state, _) = MfaFlowReducer.reduce(state, .select(id: "alpha:0"), registry: registry)
        #expect(state.phase == .inFactor)
        (state, _) = MfaFlowReducer.reduce(state, .switchFactor(token: state.token), registry: registry)
        #expect(state.phase == .choosing)
    }

    @Test func theReducer_cannotSwitchAwayFromASingleCheck() {
        let registry = MfaFactorRegistry([setup, check])
        let (state, _) = MfaFlowReducer.reduce(MfaFlowState(), .menu([checkOffer], token: 0), registry: registry)

        #expect(state.phase == .inFactor)
        #expect(!state.canSwitch)
    }
}
