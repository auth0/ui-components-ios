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

/// How tall a sheet may get.
enum BottomSheetSize: Equatable, Sendable {
    /// As tall as its content, up to nearly the whole screen. It grows while the keyboard is up, and the user can
    /// drag it to its largest height. The default.
    case adaptive
    /// Half the screen, always: the content scrolls inside it, the keyboard doesn't grow it and there is no larger
    /// height to drag to. For a short step that should leave the screen behind it in view, such as a phone number or
    /// a code.
    case half
    /// Two thirds of the screen, always, with the same rules as ``half``. For a step with more to read than a number or
    /// a code, such as a recovery code to save.
    case tall

    /// Whether the height is set by the size and never by the content or the keyboard.
    var isFixed: Bool { self != .adaptive }
}

/// The rules of the bottom sheet as plain values a test can read.
///
/// ``Auth0BottomSheet`` draws and ``Auth0BottomSheetModifier`` presents; neither decides these. The sizes in points
/// (a minimum height, the close button) are theme tokens, so a rule that needs one takes it as an argument.
enum BottomSheetBehavior {

    /// A sheet takes at most this share of the screen it comes up over: the screen behind stays in view.
    static let maxHeightFraction: CGFloat = 0.92

    /// The share of the screen a ``BottomSheetSize/tall`` sheet takes: about two thirds.
    static let tallFraction: CGFloat = 0.65

    /// A keyboard shorter than this is not one that covers a sheet: the shortcut bar an iPad shows with a hardware
    /// keyboard is about 55 points, a software keyboard is well over 200.
    static let minimumKeyboardHeight: CGFloat = 120

    /// Whether a keyboard of this height, as the system announces it, is one that can cover the sheet's footer.
    static func keyboardCoversSheet(height: CGFloat) -> Bool {
        height.isFinite && height >= minimumKeyboardHeight
    }

    /// The size a sheet is given. At an accessibility text size a half or tall sheet is too short for its heading, its
    /// content and its footer at once, so it takes the height of its content, up to nearly the whole screen, and the
    /// content scrolls.
    static func effectiveSize(_ requested: BottomSheetSize, isAccessibilityText: Bool) -> BottomSheetSize {
        isAccessibilityText ? .adaptive : requested
    }

    /// The height to give the sheet.
    ///
    /// - Parameters:
    ///   - contentHeight: What the sheet needs, as measured. Zero, negative or not a number counts as not measured.
    ///   - containerHeight: The height of the window the sheet comes up over.
    ///   - minimumHeight: A sheet is never shorter than this, so a one-line sheet still reads as a sheet.
    static func layout(contentHeight: CGFloat, containerHeight: CGFloat, minimumHeight: CGFloat) -> BottomSheetLayout {
        guard contentHeight.isFinite, contentHeight > 0 else { return .unmeasured }
        let wanted = max(contentHeight, minimumHeight).rounded(.up)
        // Without a screen height there is no ceiling to hold the sheet to.
        guard containerHeight.isFinite, containerHeight > 0 else { return .fitted(wanted) }
        return wanted >= containerHeight * maxHeightFraction ? .full : .fitted(wanted)
    }

    /// The height of a sheet that is a window (macOS, visionOS), where there are no detents: the content's, never more
    /// than the ceiling a sheet may take of the screen (the content then scrolls) and never less than the minimum.
    /// `nil` until the content is measured. Without a screen height there is no ceiling to hold it to.
    static func windowedHeight(contentHeight: CGFloat, containerHeight: CGFloat, minimumHeight: CGFloat) -> CGFloat? {
        switch layout(contentHeight: contentHeight, containerHeight: containerHeight, minimumHeight: minimumHeight) {
        case .unmeasured: return nil
        case let .fitted(height): return height
        case .full: return max(minimumHeight, (containerHeight * maxHeightFraction).rounded(.down))
        }
    }

    /// What the sheet does when the user asks to leave it (the escape gesture, or Esc).
    enum Escape: Equatable {
        /// Nothing: a request is running.
        case stay
        /// The close button's action, so the caller hears about it as from a tap.
        case callClose
        /// The sheet closes itself: it has no close button.
        case dismiss
    }

    /// The answer to the escape gesture. Every sheet has one, even with no title and no close button, so VoiceOver and
    /// Switch Control users always have a way out; only a lock stops it.
    static func escape(hasClose: Bool, isLocked: Bool) -> Escape {
        isLocked ? .stay : (hasClose ? .callClose : .dismiss)
    }

    /// Whether the footer leaves the bottom of the sheet and sits right under the content.
    ///
    /// A half or tall sheet keeps its height, so the system lifts the whole sheet when the keyboard comes up, and not
    /// always by enough: a footer pinned to the sheet's bottom can stay behind the keyboard. Under the content it is
    /// always above it. An adaptive sheet grows to make room, so its footer stays pinned.
    ///
    /// At an accessibility text size the footer always follows the content: pinned, a footer of large text can leave
    /// the content no height at all.
    static func footerFollowsContent(size: BottomSheetSize, hasFooter: Bool, isKeyboardUp: Bool,
                                     isAccessibilityText: Bool) -> Bool {
        hasFooter && (isAccessibilityText || (size.isFixed && isKeyboardUp))
    }

    /// Whether the title and subtitle scroll with the content instead of staying pinned above it. Pinned, they keep
    /// the heading in reach; at an accessibility text size they can take the whole sheet, so they scroll and only the
    /// close button stays.
    static func headingScrollsWithContent(isAccessibilityText: Bool) -> Bool {
        isAccessibilityText
    }

    /// Whether the content's request to close the sheet (`auth0BottomSheetDismiss`) is honoured: not while a request
    /// runs (the sheet's one lock), and not for a sheet that is already going away, which has taken its follow-up.
    static func acceptsDismiss(isPresented: Bool, isDismissLocked: Bool) -> Bool {
        isPresented && !isDismissLocked
    }

    /// Whether the sheet reacts to the keyboard: an adaptive sheet grows to make room, a half sheet stays put.
    static func growsWithKeyboard(_ size: BottomSheetSize) -> Bool {
        size == .adaptive
    }
}
