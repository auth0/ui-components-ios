import CoreGraphics
import Foundation

/// How tall the sheet is, from what its content needs.
enum BottomSheetLayout: Equatable {
    /// Nothing is measured yet: use a middle height so the sheet doesn't jump when the measure arrives.
    case unmeasured
    /// The content fits: the sheet is exactly this tall.
    case fitted(CGFloat)
    /// The content needs more than the sheet may take: the sheet is as tall as it can be and the content scrolls.
    case full
}

/// The rules of the bottom sheet as plain values a test can read.
///
/// ``Auth0BottomSheet`` draws and ``Auth0BottomSheetModifier`` presents; neither decides these.
enum BottomSheetBehavior {

    /// The close button's touch target, in points. Its circle is smaller.
    static let closeTargetSize: CGFloat = 44

    /// The close button's visible circle, in points.
    static let closeCircleSize: CGFloat = 40

    /// A sheet is never shorter than this, so a one-line sheet still reads as a sheet.
    /// How dim a locked button is.
    static let lockedOpacity: Double = 0.4

    static let minimumHeight: CGFloat = 220

    /// A sheet takes at most this share of the screen it comes up over: the screen behind stays in view.
    static let maxHeightFraction: CGFloat = 0.92

    /// Whether the user may close the sheet now, by dragging it down or tapping outside it.
    ///
    /// While a request runs the sheet stays, because closing would leave the request with no screen to report to.
    static func canDismiss(isDismissLocked: Bool) -> Bool {
        !isDismissLocked
    }

    /// The height to give the sheet.
    ///
    /// - Parameters:
    ///   - contentHeight: What the sheet needs, as measured. Zero, negative or not a number counts as not measured.
    ///   - containerHeight: The height of the screen the sheet comes up over.
    static func layout(contentHeight: CGFloat, containerHeight: CGFloat) -> BottomSheetLayout {
        guard contentHeight.isFinite, contentHeight > 0 else { return .unmeasured }
        let wanted = max(contentHeight, minimumHeight).rounded(.up)
        // Without a screen height there is no ceiling to hold the sheet to.
        guard containerHeight.isFinite, containerHeight > 0 else { return .fitted(wanted) }
        return wanted >= containerHeight * maxHeightFraction ? .full : .fitted(wanted)
    }

    /// Whether a divider is drawn under the row at `index` of `count`: between rows, never after the last one.
    static func showsDivider(after index: Int, of count: Int) -> Bool {
        index >= 0 && index < count - 1
    }
}
