@testable import Auth0UniversalComponents
import CoreGraphics
import Testing

/// The sheet's detent decisions, driven as events: what it measured, what the user did, the keyboard.
@Suite
struct BottomSheetPresentationTests {

    private let minimum: CGFloat = 220

    private func sheet(size: BottomSheetSize = .adaptive, content: CGFloat = 0, window: CGFloat = 852)
        -> BottomSheetPresentation {
        var sheet = BottomSheetPresentation()
        sheet.containerMeasured(window)
        sheet.appeared(size: size)
        if content > 0 { sheet.contentMeasured(content) }
        return sheet
    }

    private func selected(_ sheet: BottomSheetPresentation) -> BottomSheetDetent {
        sheet.selected(minimumHeight: minimum)
    }

    private func detents(_ sheet: BottomSheetPresentation) -> [BottomSheetDetent] {
        sheet.detents(minimumHeight: minimum)
    }

    // MARK: Ready

    @Test func anAdaptiveSheet_isHiddenUntilItsContentIsMeasured() {
        var sheet = sheet()
        #expect(!sheet.isReady)
        #expect(detents(sheet) == [.half, .full], "a middle height holds the place until the measure arrives")

        sheet.contentMeasured(400)

        #expect(sheet.isReady)
        #expect(detents(sheet) == [.fitted(400), .full])
    }

    @Test func aHalfSheet_needsNoMeasure() {
        #expect(sheet(size: .half).isReady)
    }

    @Test func aSheetThatHasNotAppeared_isNotReady() {
        var sheet = BottomSheetPresentation()
        sheet.contentMeasured(400)
        #expect(!sheet.isReady)
    }

    @Test func headingFocus_isRequestedOnceTheSheetIsReady_notBefore() {
        var sheet = BottomSheetPresentation()
        sheet.appeared(size: .adaptive)
        #expect(sheet.headingFocusRequest == 0)

        sheet.contentMeasured(400)
        #expect(sheet.headingFocusRequest == 1)

        sheet.contentMeasured(420)
        #expect(sheet.headingFocusRequest == 1, "a new measure is not a new sheet")
    }

    @Test func headingFocus_isRequestedForAHalfSheetWhenItAppears() {
        var sheet = BottomSheetPresentation()
        sheet.appeared(size: .half)
        #expect(sheet.headingFocusRequest == 1)
    }

    // MARK: Detents

    @Test func contentThatFits_restsAtItsHeight_andCanBeDraggedToTheLargest() {
        let sheet = sheet(content: 400)
        #expect(selected(sheet) == .fitted(400))
        #expect(detents(sheet) == [.fitted(400), .full])
    }

    @Test func contentTallerThanTheScreen_hasOnlyTheLargestHeight() {
        let sheet = sheet(content: 900)
        #expect(detents(sheet) == [.full])
        #expect(selected(sheet) == .full)
    }

    @Test func theUsersDrag_staysUntilTheyDragBack() {
        var sheet = sheet(content: 400)
        sheet.userMoved(toLargest: true, minimumHeight: minimum)
        #expect(selected(sheet) == .full)

        sheet.userMoved(toLargest: false, minimumHeight: minimum)
        #expect(selected(sheet) == .fitted(400))
    }

    // MARK: Keyboard

    @Test func theKeyboard_growsTheSheet_andItComesBackWhenTheKeyboardGoes() {
        var sheet = sheet(content: 400)

        sheet.keyboard(isUp: true)
        #expect(selected(sheet) == .full)

        sheet.keyboard(isUp: false)
        #expect(selected(sheet) == .fitted(400))
    }

    /// The reported bug: drag to the largest, focus a field, put the keyboard away, and the sheet collapsed.
    @Test func aSheetTheUserDraggedUp_staysUpAfterTheKeyboardGoes() {
        var sheet = sheet(content: 400)
        sheet.userMoved(toLargest: true, minimumHeight: minimum)

        sheet.keyboard(isUp: true)
        sheet.keyboard(isUp: false)

        #expect(selected(sheet) == .full)
    }

    /// The system writes the largest height back when the keyboard made it the one, and that is not the user's choice.
    @Test func theLargestHeightTheSystemWritesBackForTheKeyboard_isNotLatched() {
        var sheet = sheet(content: 400)
        sheet.keyboard(isUp: true)

        sheet.userMoved(toLargest: true, minimumHeight: minimum)
        sheet.keyboard(isUp: false)

        #expect(selected(sheet) == .fitted(400))
    }

    // MARK: Transient layouts

    /// The reported bug: an inline error made the content too tall for a moment, and the sheet stayed full height.
    @Test func contentThatIsTooTallForAMoment_doesNotLeaveTheSheetFullHeight() {
        var sheet = sheet(content: 400)

        sheet.contentMeasured(900)
        sheet.userMoved(toLargest: true, minimumHeight: minimum)
        #expect(selected(sheet) == .full)
        sheet.contentMeasured(400)

        #expect(selected(sheet) == .fitted(400))
    }

    // MARK: Half

    @Test func aHalfSheet_hasOneHeight_whateverTheContent() {
        #expect(detents(sheet(size: .half)) == [.half])
        #expect(detents(sheet(size: .half, content: 900)) == [.half])
        #expect(detents(sheet(size: .half, content: 100)) == [.half])
        #expect(detents(sheet(size: .tall)) == [.tall], "a tall sheet has one height too")
        #expect(detents(sheet(size: .tall, content: 900)) == [.tall])
        #expect(sheet(size: .tall).isReady, "a tall sheet needs no measure to know its height")
    }

    @Test func aSheetCanBeAskedForAnotherSizeWhileItIsUp() {
        var sheet = sheet(size: .half)
        #expect(detents(sheet) == [.half])

        sheet.resized(to: .tall)

        #expect(detents(sheet) == [.tall])
        #expect(selected(sheet) == .tall)
        #expect(sheet.isReady)
    }

    /// The modifier builds the sheet before any event stored the size it asks for: a tall sheet must not come up at
    /// the adaptive sheet's heights and then move.
    @Test func aSheetAnswersForTheSizeItIsAskedFor_beforeAnyEventStoredIt() {
        var fresh = BottomSheetPresentation()
        fresh.containerMeasured(852)
        #expect(detents(fresh) == [.half, .full], "what a sheet that knows no size offers")

        #expect(detents(fresh.sized(.tall)) == [.tall])
        #expect(selected(fresh.sized(.tall)) == .tall)
        #expect(detents(fresh.sized(.half)) == [.half])
        #expect(fresh.sized(.half).fittedHeight(minimumHeight: minimum) == nil)
    }

    @Test func aSheetThatWasTall_answersAdaptiveWhenItIsAskedToBe() {
        var tall = sheet(size: .tall)
        tall.reset()
        tall.containerMeasured(852)
        tall.contentMeasured(400)

        #expect(detents(tall.sized(.adaptive)) == [.fitted(400), .full])
    }

    @Test func aHalfSheet_ignoresTheKeyboardAndTheDrag() {
        var sheet = sheet(size: .half, content: 400)

        sheet.keyboard(isUp: true)
        sheet.userMoved(toLargest: true, minimumHeight: minimum)

        #expect(selected(sheet) == .half)
        sheet.keyboard(isUp: false)
        #expect(selected(sheet) == .half)
    }

    @Test func aHalfSheet_isNotFitted_soAWindowDoesNotResizeIt() {
        #expect(sheet(size: .half, content: 400).fittedHeight(minimumHeight: minimum) == nil)
        #expect(sheet(content: 400).fittedHeight(minimumHeight: minimum) == 400)
    }

    @Test func aWindowedSheet_isCappedAtTheCeiling_notAsTallAsItsContent() {
        let ceiling = (852 * BottomSheetBehavior.maxHeightFraction).rounded(.down)
        #expect(sheet(content: 1500).fittedHeight(minimumHeight: minimum) == ceiling)
        #expect(sheet(content: 900).fittedHeight(minimumHeight: minimum) == ceiling)
        #expect(sheet(content: 700).fittedHeight(minimumHeight: minimum) == 700)
    }

    @Test func aNewWindowHeight_evaluatesTheLayoutAgain() {
        var sheet = sheet(content: 700, window: 852)
        #expect(sheet.layout(minimumHeight: minimum) == .fitted(700))

        sheet.containerMeasured(600)
        #expect(sheet.layout(minimumHeight: minimum) == .full)
        let ceiling = (600 * BottomSheetBehavior.maxHeightFraction).rounded(.down)
        #expect(sheet.fittedHeight(minimumHeight: minimum) == ceiling)

        sheet.containerMeasured(1024)
        #expect(sheet.layout(minimumHeight: minimum) == .fitted(700))
        #expect(selected(sheet) == .fitted(700))
    }

    // MARK: Reset

    @Test func whenTheSheetGoes_nothingItMeasuredCarriesToTheNextOne() {
        var sheet = sheet(content: 700)
        sheet.userMoved(toLargest: true, minimumHeight: minimum)
        sheet.keyboard(isUp: true)

        sheet.reset()
        sheet.appeared(size: .adaptive)
        sheet.contentMeasured(300)

        #expect(selected(sheet) == .fitted(300))
        #expect(!sheet.isKeyboardUp)
    }

    @Test func theWindowHeight_survivesAReset() {
        var sheet = sheet(window: 852)
        sheet.reset()
        #expect(sheet.containerHeight == 852)
    }

    @Test func afterAReset_thereIsNothingToShowUntilTheNextMeasure() {
        var sheet = sheet(content: 700)
        sheet.reset()
        #expect(!sheet.isReady)
        #expect(sheet.layout(minimumHeight: minimum) == .unmeasured)
    }
}

@Suite
struct BottomSheetMeasureTests {

    @Test func theParts_addUpToWhatTheSheetNeeds() {
        let measure = BottomSheetMeasure(header: 100, content: 200, footer: 80, bottomInset: 34)
        #expect(measure.total == 414)
    }

    /// Two sheets alive at once (a host swapping screens) report the same parts; they are not added together.
    @Test func twoSheetsAtOnce_areNotSummed() {
        let first = BottomSheetMeasure(header: 100, content: 200, footer: 80, bottomInset: 34)
        let second = BottomSheetMeasure(header: 100, content: 150, footer: 80, bottomInset: 34)
        #expect(first.merged(with: second).total == 414)
    }

    @Test func partsReportedSeparately_comeTogether() {
        let merged = BottomSheetMeasure(header: 100).merged(with: BottomSheetMeasure(content: 200))
            .merged(with: BottomSheetMeasure(bottomInset: 34))
        #expect(merged == BottomSheetMeasure(header: 100, content: 200, footer: 0, bottomInset: 34))
    }

    @Test func aSheetWithNoFooter_addsNoBand() {
        #expect(BottomSheetMeasure(header: 100, content: 200, bottomInset: 34).total == 334)
    }
}

@Suite
struct BottomSheetFollowUpTests {

    @Test func whatFollowsAChoice_runsOnce_afterTheDismissal() {
        var followUp = BottomSheetFollowUp()
        var ran = 0
        followUp.schedule { ran += 1 }
        #expect(ran == 0, "scheduling does not run it: the sheet is still going away")

        followUp.take()?()
        followUp.take()?()

        #expect(ran == 1)
    }

    @Test func aSheetSwipedAway_hasNothingToRun() {
        var followUp = BottomSheetFollowUp()
        #expect(followUp.take() == nil)
    }

    @Test func theLatestChoiceWins() {
        var followUp = BottomSheetFollowUp()
        var picked: [String] = []
        followUp.schedule { picked.append("first") }
        followUp.schedule { picked.append("second") }

        followUp.take()?()

        #expect(picked == ["second"])
    }
}
