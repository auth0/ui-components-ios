@testable import Auth0UniversalComponents
import CoreGraphics
import Testing

@Suite
struct BottomSheetBehaviorTests {

    private let minimum: CGFloat = 220

    private func layout(_ content: CGFloat, in container: CGFloat) -> BottomSheetLayout {
        BottomSheetBehavior.layout(contentHeight: content, containerHeight: container, minimumHeight: minimum)
    }

    @Test func nothingMeasuredYet_isUnmeasured() {
        #expect(layout(0, in: 800) == .unmeasured)
        #expect(layout(-10, in: 800) == .unmeasured)
        #expect(layout(.nan, in: 800) == .unmeasured)
        #expect(layout(.infinity, in: 800) == .unmeasured)
    }

    @Test func contentThatFits_isAsTallAsItNeeds_roundedUp() {
        #expect(layout(400.2, in: 800) == .fitted(401))
    }

    @Test func aTinySheet_isRaisedToTheMinimum_whateverTheTheme() {
        #expect(layout(80, in: 800) == .fitted(minimum))
        #expect(BottomSheetBehavior.layout(contentHeight: 80, containerHeight: 800, minimumHeight: 300) == .fitted(300))
    }

    @Test func contentTallerThanTheCeiling_takesTheFullHeightAndScrolls() {
        let ceiling = 800 * BottomSheetBehavior.maxHeightFraction
        #expect(layout(ceiling, in: 800) == .full)
        #expect(layout(900, in: 800) == .full)
        #expect(layout(ceiling - 2, in: 800) != .full)
    }

    @Test func withoutAScreenHeight_thereIsNoCeiling() {
        #expect(layout(5000, in: 0) == .fitted(5000))
    }

    /// The ceiling is the window's height. A view the sheet is attached to is often much shorter (a button, a row);
    /// measuring that made every sheet full height, which is why the container is the window.
    @Test func aSmallContainer_isWhyTheWindowIsMeasured() {
        #expect(layout(300, in: 100) == .full)
        #expect(layout(300, in: 852) == .fitted(300))
    }

    @Test func onlyAnAdaptiveSheetGrowsWithTheKeyboard() {
        #expect(BottomSheetBehavior.growsWithKeyboard(.adaptive))
        #expect(!BottomSheetBehavior.growsWithKeyboard(.half))
        #expect(!BottomSheetBehavior.growsWithKeyboard(.tall))
    }

    @Test func theFooterSitsUnderTheContent_onAFixedSheetWhileTheKeyboardIsUp() {
        for size in [BottomSheetSize.half, .tall] {
            #expect(BottomSheetBehavior.footerFollowsContent(size: size, hasFooter: true, isKeyboardUp: true))
            #expect(!BottomSheetBehavior.footerFollowsContent(size: size, hasFooter: true, isKeyboardUp: false))
            #expect(!BottomSheetBehavior.footerFollowsContent(size: size, hasFooter: false, isKeyboardUp: true))
        }
        #expect(!BottomSheetBehavior.footerFollowsContent(size: .adaptive, hasFooter: true, isKeyboardUp: true),
                "an adaptive sheet grows with the keyboard, so its footer stays pinned")
    }

    @Test func aShortcutBar_isNotAKeyboardThatCoversTheSheet() {
        #expect(!BottomSheetBehavior.keyboardCoversSheet(height: 55), "the bar an iPad shows with a hardware keyboard")
        #expect(!BottomSheetBehavior.keyboardCoversSheet(height: 0))
        #expect(!BottomSheetBehavior.keyboardCoversSheet(height: .nan))
        #expect(BottomSheetBehavior.keyboardCoversSheet(height: 291), "a software keyboard on an iPhone")
        #expect(BottomSheetBehavior.keyboardCoversSheet(height: BottomSheetBehavior.minimumKeyboardHeight))
    }

    @Test func atAnAccessibilityTextSize_aFixedSheetTakesTheHeightOfItsContent() {
        for size in [BottomSheetSize.adaptive, .half, .tall] {
            #expect(BottomSheetBehavior.effectiveSize(size, isAccessibilityText: false) == size)
            #expect(BottomSheetBehavior.effectiveSize(size, isAccessibilityText: true) == .adaptive)
        }
    }
}
