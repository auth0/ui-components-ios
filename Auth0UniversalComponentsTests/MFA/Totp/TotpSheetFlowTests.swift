@testable import Auth0UniversalComponents
import Testing

/// The authenticator app's sheet as the Core runs it: the real factor and session behind a scripted transport, with
/// another way to verify beside it (so there is a list) or alone (so there is not).
@Suite
@MainActor
struct TotpSheetFlowTests {

    private let transport = ScriptedTotpTransport()
    private let other = ScriptedFactor(.beta, rank: 20)
    private let committer = FakeCommitter()
    private let finish = FinishLog()
    private let totpOffer = scriptedOffer("totp", factor: .totp)
    private let otherOffer = scriptedOffer("beta:0", factor: .beta, label: "Beta")

    private func controller(_ offers: [MfaFactorOffer]) -> MfaController {
        MfaController(initialOffers: offers, registry: MfaFactorRegistry([TotpFactor(transport: transport), other]),
                      committer: committer, onFinish: { [finish] in finish.record($0) })
    }

    /// The controller on the code step, with a list of two ways behind it.
    private func onTheCodeSheet() -> MfaController {
        let sut = controller([totpOffer, otherOffer])
        sut.start()
        list(sut)?.select("totp")
        return sut
    }

    private func list(_ sut: MfaController) -> AuthenticatorListModel? {
        if case let .authenticatorList(model) = sut.step { return model }
        return nil
    }

    private func factorStep(_ sut: MfaController) -> MfaFactorStep? {
        if case let .factor(step) = sut.step { return step }
        return nil
    }

    private func code(_ sut: MfaController) -> TotpChallengeModel? {
        factorStep(sut)?.model as? TotpChallengeModel
    }

    // MARK: Opening

    @Test func withAListToGoBackTo_theCodeRisesOnASheetOverIt() {
        let sut = onTheCodeSheet()

        let step = factorStep(sut)
        #expect(step?.factor == .totp)
        #expect(step?.behind?.rows.map(\.id) == ["beta:0", "totp"], "the list stays behind the sheet")
        #expect(step?.isLocked == false)
        #expect(step?.isTall == false, "a field and a button need only the half sheet")
        #expect(code(sut)?.canSwitch == true)
        #expect(transport.log.isEmpty, "nothing is sent before the user types a code")
    }

    @Test func theSheetIsDrawnWhereTheCoreMeansToPutIt() {
        let withList = onTheCodeSheet()
        #expect(factorStep(withList)?.behind != nil)
        #expect(code(withList).map(TotpSurface.init(for:)) == .sheet)

        let alone = controller([totpOffer])
        alone.start()
        #expect(factorStep(alone)?.behind == nil)
        #expect(code(alone).map(TotpSurface.init(for:)) == .screen)
    }

    // MARK: Closing

    @Test func closingTheSheet_goesBackToTheList() {
        let sut = onTheCodeSheet()

        factorStep(sut)?.dismiss()

        #expect(list(sut)?.rows.map(\.id) == ["beta:0", "totp"])
        #expect(finish.results.isEmpty, "going back is not the end of the flow")
    }

    @Test func theCloseButton_goesBackToTheList_likeASwipe() {
        let sut = onTheCodeSheet()

        code(sut)?.switchFactor()

        #expect(list(sut) != nil)
    }

    // MARK: Checking a code

    @Test func whileACodeIsBeingChecked_theSheetStaysOver_theList_andIsLocked() async {
        transport.holds = true
        let sut = onTheCodeSheet()

        code(sut)?.submit("123456")
        await eventually { transport.isHolding }

        let step = factorStep(sut)
        #expect(step?.behind != nil, "the screen is kept: only Continue shows progress")
        #expect(step?.isLocked == true)
        #expect(code(sut)?.isVerifying == true)
        transport.letItAnswer()
    }

    @Test func theCloseButton_doesNothingWhileACodeIsBeingChecked() async {
        transport.holds = true
        let sut = onTheCodeSheet()
        code(sut)?.submit("123456")
        await eventually { transport.isHolding }

        code(sut)?.switchFactor()

        #expect(list(sut) == nil, "the sheet stays up until the answer comes")
        #expect(factorStep(sut)?.isLocked == true)
        transport.letItAnswer()
    }

    @Test func aWrongCode_unlocksTheSameSheet_withTheRejection() async {
        transport.verifies = [.success(.rejected)]
        let sut = onTheCodeSheet()

        code(sut)?.submit("000000")
        await eventually { code(sut)?.isCodeRejected == true }

        let step = factorStep(sut)
        #expect(step?.behind != nil, "the sheet stays up")
        #expect(step?.isLocked == false)
        #expect(code(sut)?.isVerifying == false)
        #expect(finish.results.isEmpty)
    }

    @Test func afterAWrongCode_theRightOneSignsInOnce() async {
        transport.verifies = [.success(.rejected), .success(.verified)]
        let sut = onTheCodeSheet()

        code(sut)?.submit("000000")
        await eventually { code(sut)?.isCodeRejected == true }
        code(sut)?.submit("123456")
        await eventually { !finish.results.isEmpty }

        #expect(transport.log == ["verify 000000", "verify 123456"])
        #expect(finish.results == [nil], "the flow ends once, signed in")
        #expect(committer.stored == 1, "the credentials are handed over once")
    }

    @Test func aDroppedConnection_keepsTheSheet_unlocked_andTheSameCodeCanBeSentAgain() async {
        transport.verifies = [.failure(.network), .success(.verified)]
        let sut = onTheCodeSheet()

        code(sut)?.submit("123456")
        await eventually { code(sut)?.requestError == .network }
        #expect(factorStep(sut)?.behind != nil)
        #expect(factorStep(sut)?.isLocked == false)

        code(sut)?.submit("123456")
        await eventually { !finish.results.isEmpty }
        #expect(transport.log == ["verify 123456", "verify 123456"])
        #expect(finish.results == [nil])
    }

    @Test func tooManyWrongCodes_endTheFlow_andTheSheetGoes() async {
        transport.verifies = [.failure(.tooManyAttempts)]
        let sut = onTheCodeSheet()

        code(sut)?.submit("000000")
        await eventually { !finish.results.isEmpty }

        #expect(finish.results == [.tooManyAttempts])
        #expect(factorStep(sut) == nil)
        #expect(committer.stored == 0)
    }

    // MARK: A menu of one

    @Test func withNoList_theCodeStaysOnTheFullScreen_whileItIsChecked() async {
        transport.holds = true
        transport.verifies = [.success(.rejected)]
        let sut = controller([totpOffer])
        sut.start()
        #expect(factorStep(sut)?.behind == nil)

        code(sut)?.submit("000000")
        await eventually { transport.isHolding }
        #expect(factorStep(sut)?.behind == nil, "it must not flip to a sheet over a list of one and back")
        #expect(factorStep(sut)?.isLocked == false, "the full screen has nothing to lock")
        #expect(code(sut)?.isVerifying == true)

        transport.letItAnswer()
        await eventually { code(sut)?.isCodeRejected == true }
        #expect(factorStep(sut)?.behind == nil)
    }
}
