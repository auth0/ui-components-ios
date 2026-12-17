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

    private func footerFollows(_ size: BottomSheetSize, hasFooter: Bool = true, keyboard: Bool,
                               largeText: Bool = false) -> Bool {
        BottomSheetBehavior.footerFollowsContent(size: size, hasFooter: hasFooter, isKeyboardUp: keyboard,
                                                 isAccessibilityText: largeText)
    }

    @Test func theFooterSitsUnderTheContent_onAFixedSheetWhileTheKeyboardIsUp() {
        for size in [BottomSheetSize.half, .tall] {
            #expect(footerFollows(size, keyboard: true))
            #expect(!footerFollows(size, keyboard: false))
            #expect(!footerFollows(size, hasFooter: false, keyboard: true))
        }
        #expect(!footerFollows(.adaptive, keyboard: true),
                "an adaptive sheet grows with the keyboard, so its footer stays pinned")
    }

    @Test func atAnAccessibilityTextSize_theFooterScrollsWithTheContent_whateverTheSizeOrTheKeyboard() {
        for size in [BottomSheetSize.adaptive, .half, .tall] {
            for keyboard in [false, true] {
                #expect(footerFollows(size, keyboard: keyboard, largeText: true), "\(size), keyboard \(keyboard)")
                #expect(!footerFollows(size, hasFooter: false, keyboard: keyboard, largeText: true),
                        "a sheet without a footer has none to move")
            }
        }
        #expect(!footerFollows(.adaptive, keyboard: false, largeText: false), "at other sizes it stays pinned")
    }

    @Test func atAnAccessibilityTextSize_theHeadingScrolls_andAtOtherSizesItIsPinned() {
        #expect(BottomSheetBehavior.headingScrollsWithContent(isAccessibilityText: true))
        #expect(!BottomSheetBehavior.headingScrollsWithContent(isAccessibilityText: false))
    }

    @Test func theContentClosesTheSheet_onlyWhileItIsUpAndNotLocked() {
        #expect(BottomSheetBehavior.acceptsDismiss(isPresented: true, isDismissLocked: false))
        #expect(!BottomSheetBehavior.acceptsDismiss(isPresented: true, isDismissLocked: true),
                "a request is running: the sheet stays up")
        #expect(!BottomSheetBehavior.acceptsDismiss(isPresented: false, isDismissLocked: false),
                "a sheet already going away has taken its follow-up")
        #expect(!BottomSheetBehavior.acceptsDismiss(isPresented: false, isDismissLocked: true))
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

    // MARK: A window instead of detents (macOS, visionOS)

    private func windowed(_ content: CGFloat, in container: CGFloat) -> CGFloat? {
        BottomSheetBehavior.windowedHeight(contentHeight: content, containerHeight: container, minimumHeight: minimum)
    }

    @Test func aWindowedSheet_isAsTallAsItsContent_untilTheCeiling() {
        #expect(windowed(0, in: 900) == nil)
        #expect(windowed(400, in: 900) == 400)
        #expect(windowed(80, in: 900) == minimum)
        #expect(windowed(5000, in: 0) == 5000, "without a screen height there is no ceiling")
    }

    @Test func aWindowedSheetTallerThanTheCeiling_isCappedAndItsContentScrolls() {
        let ceiling = (900 * BottomSheetBehavior.maxHeightFraction).rounded(.down)
        #expect(windowed(1500, in: 900) == ceiling)
        #expect(windowed(ceiling, in: 900) == ceiling)
        #expect(windowed(ceiling - 2, in: 900) == ceiling - 2, "shorter than the ceiling is not capped")
        #expect(windowed(1500, in: 100) == minimum, "never below the minimum, whatever the screen")
    }

    // MARK: Escape

    @Test func theEscapeGesture_closesASheetWithNeitherATitleNorACloseButton() {
        #expect(BottomSheetBehavior.escape(hasClose: false, isLocked: false) == .dismiss)
        #expect(BottomSheetBehavior.escape(hasClose: true, isLocked: false) == .callClose)
    }

    @Test func theEscapeGesture_doesNothingWhileTheSheetIsLocked() {
        #expect(BottomSheetBehavior.escape(hasClose: false, isLocked: true) == .stay)
        #expect(BottomSheetBehavior.escape(hasClose: true, isLocked: true) == .stay)
    }
}
