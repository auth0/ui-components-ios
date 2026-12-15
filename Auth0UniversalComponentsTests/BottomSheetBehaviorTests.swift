@testable import Auth0UniversalComponents
import CoreGraphics
import Testing

@Suite
struct BottomSheetBehaviorTests {

    // MARK: Dismissing

    @Test func idle_theSheetCanBeDismissed() {
        #expect(BottomSheetBehavior.canDismiss(isDismissLocked: false))
    }

    @Test func whileARequestRuns_theSheetStays() {
        #expect(!BottomSheetBehavior.canDismiss(isDismissLocked: true))
    }

    // MARK: Height

    @Test func nothingMeasuredYet_isUnmeasured() {
        #expect(BottomSheetBehavior.layout(contentHeight: 0, containerHeight: 800) == .unmeasured)
        #expect(BottomSheetBehavior.layout(contentHeight: -10, containerHeight: 800) == .unmeasured)
        #expect(BottomSheetBehavior.layout(contentHeight: .nan, containerHeight: 800) == .unmeasured)
        #expect(BottomSheetBehavior.layout(contentHeight: .infinity, containerHeight: 800) == .unmeasured)
    }

    @Test func contentThatFits_isAsTallAsItNeeds_roundedUp() {
        #expect(BottomSheetBehavior.layout(contentHeight: 400.2, containerHeight: 800) == .fitted(401))
    }

    @Test func aTinySheet_isRaisedToTheMinimum() {
        #expect(BottomSheetBehavior.layout(contentHeight: 80, containerHeight: 800)
                == .fitted(BottomSheetBehavior.minimumHeight))
    }

    @Test func contentTallerThanTheCeiling_takesTheFullHeightAndScrolls() {
        let ceiling = 800 * BottomSheetBehavior.maxHeightFraction
        #expect(BottomSheetBehavior.layout(contentHeight: ceiling, containerHeight: 800) == .full)
        #expect(BottomSheetBehavior.layout(contentHeight: 900, containerHeight: 800) == .full)
        #expect(BottomSheetBehavior.layout(contentHeight: ceiling - 2, containerHeight: 800) != .full)
    }

    @Test func withoutAScreenHeight_thereIsNoCeiling() {
        #expect(BottomSheetBehavior.layout(contentHeight: 5000, containerHeight: 0) == .fitted(5000))
    }

    // MARK: Close button

    @Test func theCloseButton_hasATouchTargetOfAtLeast44Points() {
        #expect(BottomSheetBehavior.closeTargetSize >= 44)
        #expect(BottomSheetBehavior.closeCircleSize <= BottomSheetBehavior.closeTargetSize)
    }

    @Test func aLockedButton_isDimmed_butStillThere() {
        #expect(BottomSheetBehavior.lockedOpacity > 0 && BottomSheetBehavior.lockedOpacity < 1)
    }

    // MARK: Rows of choices

    @Test func aDivider_goesBetweenRows_neverAfterTheLastOne() {
        #expect(BottomSheetBehavior.showsDivider(after: 0, of: 3))
        #expect(BottomSheetBehavior.showsDivider(after: 1, of: 3))
        #expect(!BottomSheetBehavior.showsDivider(after: 2, of: 3))
    }

    @Test func oneRow_hasNoDivider_andNoRowsHaveNone() {
        #expect(!BottomSheetBehavior.showsDivider(after: 0, of: 1))
        #expect(!BottomSheetBehavior.showsDivider(after: 0, of: 0))
        #expect(!BottomSheetBehavior.showsDivider(after: -1, of: 3))
    }
}
