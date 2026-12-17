import SwiftUI

/// Closes the sheet it is read in, and runs an action once the sheet is gone. While the sheet is locked
/// (`isDismissLocked`) it does nothing, and the action doesn't run.
///
/// Presenting another sheet while this one is still going away can be dropped by the system, so what follows a
/// choice goes in `then`: the modifier runs it from the sheet's own dismissal, never in the same tick.
struct Auth0BottomSheetDismiss {
    fileprivate let run: (_ then: (() -> Void)?) -> Void

    func callAsFunction(then followUp: (() -> Void)? = nil) {
        run(followUp)
    }

    /// Outside a sheet there is nothing to close, so the action just runs.
    static let none = Auth0BottomSheetDismiss { followUp in followUp?() }

    init(_ run: @escaping (_ then: (() -> Void)?) -> Void) {
        self.run = run
    }
}

private struct BottomSheetDismissKey: EnvironmentKey {
    static let defaultValue = Auth0BottomSheetDismiss.none
}

private struct BottomSheetLockKey: EnvironmentKey {
    static let defaultValue = false
}

private struct BottomSheetKeyboardKey: EnvironmentKey {
    static let defaultValue = false
}

private struct BottomSheetPresenceKey: EnvironmentKey {
    static let defaultValue = false
}

private struct BottomSheetSizeKey: EnvironmentKey {
    static let defaultValue = BottomSheetSize.adaptive
}

extension EnvironmentValues {
    /// Closes the sheet this view is in; see ``Auth0BottomSheetDismiss``.
    var auth0BottomSheetDismiss: Auth0BottomSheetDismiss {
        get { self[BottomSheetDismissKey.self] }
        set { self[BottomSheetDismissKey.self] = newValue }
    }

    /// True inside a sheet the modifier presents. The inputs read it to draw the outline that shows on the sheet's
    /// surface (see `SheetFieldBorder`); outside a sheet they look as they always have.
    var auth0IsInBottomSheet: Bool {
        get { self[BottomSheetPresenceKey.self] }
        set { self[BottomSheetPresenceKey.self] = newValue }
    }

    /// The size the modifier asked for, so the sheet's own layout can follow its rules.
    var auth0BottomSheetSize: BottomSheetSize {
        get { self[BottomSheetSizeKey.self] }
        set { self[BottomSheetSizeKey.self] = newValue }
    }

    /// A field in this sheet has the keyboard, and it is tall enough to cover the footer. One probe in the modifier
    /// reads it, so the sheet's height and its footer follow the same answer.
    var auth0BottomSheetIsKeyboardUp: Bool {
        get { self[BottomSheetKeyboardKey.self] }
        set { self[BottomSheetKeyboardKey.self] = newValue }
    }

    /// True while a request runs. The one lock for the sheet: dragging down and tapping outside do nothing, the close
    /// button and the rows are dimmed and ignore taps. It comes from `isDismissLocked` of the modifier, so no part
    /// of the sheet can be left open to dismissing mid-request.
    var auth0BottomSheetIsLocked: Bool {
        get { self[BottomSheetLockKey.self] }
        set { self[BottomSheetLockKey.self] = newValue }
    }
}
