import CoreGraphics

/// A height a sheet can rest at.
enum BottomSheetDetent: Equatable {
    /// Half the screen.
    case half
    /// About two thirds of the screen.
    case tall
    /// Exactly this tall: the content fits.
    case fitted(CGFloat)
    /// As tall as a sheet gets.
    case full
}

/// What the parts of a sheet measure, in points. One value is reported by every part, and the parts are merged by
/// taking the tallest of each: two sheets alive at once (a host swapping screens) never add up to one that is too tall.
struct BottomSheetMeasure: Equatable {
    /// What stays pinned above the scrolling content: the close button, and the heading unless it scrolls.
    var header: CGFloat = 0
    /// Everything that scrolls, at its natural height: the content, and the heading and footer when they scroll too.
    var content: CGFloat = 0
    /// What is pinned below the content. Zero when the sheet has no footer, or its footer scrolls.
    var footer: CGFloat = 0
    /// The bottom safe area, without the keyboard.
    var bottomInset: CGFloat = 0

    /// What the sheet needs in height.
    var total: CGFloat { header + content + footer + bottomInset }

    func merged(with other: BottomSheetMeasure) -> BottomSheetMeasure {
        BottomSheetMeasure(header: max(header, other.header), content: max(content, other.content),
                           footer: max(footer, other.footer), bottomInset: max(bottomInset, other.bottomInset))
    }
}

/// What the sheet is showing, and what it should do next, as a value a test can drive: the heights it measured, the
/// height the user chose, whether the keyboard is up. The modifier forwards events to it and draws the answer.
///
/// Three things can put a sheet at its largest height, and they stay apart so one never undoes another: the user
/// dragging it there, the keyboard coming up, and content that is too tall to fit (which makes the sheet's only
/// height the largest one, without the user having chosen it).
struct BottomSheetPresentation: Equatable {
    private(set) var size: BottomSheetSize = .adaptive
    private(set) var contentHeight: CGFloat = 0
    private(set) var containerHeight: CGFloat = 0
    /// The user dragged the sheet to its largest height, and it stays there until they drag it down.
    private(set) var userChoseLargest = false
    private(set) var isKeyboardUp = false
    private(set) var hasAppeared = false
    /// Counts up each time the sheet becomes ready to be read; a heading takes VoiceOver's focus when it changes.
    private(set) var headingFocusRequest = 0
    private var wasReady = false

    /// This sheet as it answers for `size`. The modifier reads its answers (the heights to offer, the one it rests at)
    /// while it builds the sheet, before any event could have stored the size it is asked for now: without this a
    /// sheet's first frame, or the frame after a flow asks for another size, would be drawn at the last one.
    func sized(_ size: BottomSheetSize) -> BottomSheetPresentation {
        var copy = self
        copy.size = size
        return copy
    }

    // MARK: Events

    /// The caller asked for another size while the sheet is up, as a flow does when its next step wants a taller one.
    mutating func resized(to size: BottomSheetSize) {
        self.size = size
        settle()
    }

    /// The sheet's content is on screen.
    mutating func appeared(size: BottomSheetSize) {
        self.size = size
        hasAppeared = true
        settle()
    }

    mutating func contentMeasured(_ height: CGFloat) {
        contentHeight = height
        settle()
    }

    /// The height of the window the sheet comes up over, not of the view that presents it.
    mutating func containerMeasured(_ height: CGFloat) {
        containerHeight = height
    }

    /// The keyboard came up or went away, for a field in this sheet.
    mutating func keyboard(isUp: Bool) {
        isKeyboardUp = isUp
    }

    /// The system moved the sheet to its largest height (`true`) or to a smaller one. Only a drag by the user counts:
    /// the system writes the height back when the sheet changes it itself (the keyboard, content too tall), and a
    /// half sheet has no other height.
    mutating func userMoved(toLargest: Bool, minimumHeight: CGFloat) {
        guard BottomSheetBehavior.growsWithKeyboard(size), !isKeyboardUp,
              layout(minimumHeight: minimumHeight) != .full else { return }
        userChoseLargest = toLargest
    }

    /// The sheet went away. Nothing measured for it applies to the next one, which may show other content.
    mutating func reset() {
        contentHeight = 0
        userChoseLargest = false
        isKeyboardUp = false
        hasAppeared = false
        wasReady = false
    }

    // MARK: Answers

    /// Whether the sheet knows how tall to be. Until it does its content stays hidden, so no one sees it resize.
    var isReady: Bool {
        hasAppeared && (size.isFixed || (contentHeight.isFinite && contentHeight > 0))
    }

    func layout(minimumHeight: CGFloat) -> BottomSheetLayout {
        BottomSheetBehavior.layout(contentHeight: contentHeight, containerHeight: containerHeight,
                                   minimumHeight: minimumHeight)
    }

    /// The heights the user can rest the sheet at, smallest first.
    func detents(minimumHeight: CGFloat) -> [BottomSheetDetent] {
        guard size == .adaptive else { return [size == .tall ? .tall : .half] }
        switch layout(minimumHeight: minimumHeight) {
        case .unmeasured: return [.half, .full]
        case let .fitted(height): return [.fitted(height), .full]
        case .full: return [.full]
        }
    }

    /// The height the sheet is at now.
    func selected(minimumHeight: CGFloat) -> BottomSheetDetent {
        let detents = detents(minimumHeight: minimumHeight)
        if BottomSheetBehavior.growsWithKeyboard(size), userChoseLargest || isKeyboardUp, detents.contains(.full) {
            return .full
        }
        return detents.first ?? .full
    }

    /// The height a window gives a sheet where there are no heights to pick from (macOS and visionOS): the content's
    /// own, once measured, and never more than a sheet may take of the screen (the content then scrolls).
    func fittedHeight(minimumHeight: CGFloat) -> CGFloat? {
        guard size == .adaptive else { return nil }
        return BottomSheetBehavior.windowedHeight(contentHeight: contentHeight, containerHeight: containerHeight,
                                                  minimumHeight: minimumHeight)
    }

    private mutating func settle() {
        let ready = isReady
        if ready && !wasReady { headingFocusRequest += 1 }
        wasReady = ready
    }
}

/// An action to run once the sheet is gone. Presenting another sheet while one is still going away can be dropped by
/// the system, so what follows a choice waits for the dismissal to finish.
struct BottomSheetFollowUp {
    private var action: (() -> Void)?

    mutating func schedule(_ action: (() -> Void)?) {
        self.action = action
    }

    /// The action, once: nothing is left to run after it.
    mutating func take() -> (() -> Void)? {
        defer { action = nil }
        return action
    }
}
