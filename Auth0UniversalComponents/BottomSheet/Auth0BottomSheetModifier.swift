import SwiftUI

extension View {

    /// Presents a bottom sheet.
    ///
    /// The sheet is the system's own, so dragging, the keyboard and VoiceOver behave as users expect. On macOS and
    /// visionOS, where there is no bottom sheet, the system shows its standard sheet: an adaptive sheet at its
    /// content's height, a half or tall one at the size the window itself gives it (at least the theme's minimum), as
    /// a fraction of a screen means nothing there.
    ///
    /// Attach it anywhere: the sheet is sized against the window it comes up over, not against the view it is attached
    /// to.
    ///
    /// - Parameters:
    ///   - isPresented: Whether the sheet is up. Dragging it down sets this to `false`.
    ///   - isDismissLocked: True while a request runs: dragging down, tapping outside, the close button, Esc, the rows
    ///     of choices and the content's `auth0BottomSheetDismiss` all do nothing. This is the sheet's one lock.
    ///   - size: ``BottomSheetSize/adaptive`` (the default) is as tall as its content, up to nearly the whole screen,
    ///     and grows while the keyboard is up. ``BottomSheetSize/half`` is half the screen and ``BottomSheetSize/tall``
    ///     about two thirds, and they stay there. At an accessibility text size they take the height of their content
    ///     instead, as a fixed height is too short for the text.
    ///   - onDismiss: Called after the sheet goes away, however it went.
    ///   - content: Usually an ``Auth0BottomSheet``. It can close the sheet, and run something once it is gone, with
    ///     the `auth0BottomSheetDismiss` environment value.
    func auth0BottomSheet<Sheet: View>(isPresented: Binding<Bool>, isDismissLocked: Bool = false,
                                       size: BottomSheetSize = .adaptive,
                                       onDismiss: @escaping () -> Void = {},
                                       @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(Auth0BottomSheetModifier(isPresented: isPresented, isDismissLocked: isDismissLocked, size: size,
                                          onDismiss: onDismiss, sheet: content))
    }
}

private struct Auth0BottomSheetModifier<Sheet: View>: ViewModifier {
    @Binding var isPresented: Bool
    let isDismissLocked: Bool
    let size: BottomSheetSize
    let onDismiss: () -> Void
    let sheet: () -> Sheet

    @Environment(\.auth0Theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var presentation = BottomSheetPresentation()
    @State private var followUp = BottomSheetFollowUp()

    func body(content: Content) -> some View {
        content
            .reportsWindowHeight { presentation.containerMeasured($0) }
            .sheet(isPresented: $isPresented, onDismiss: dismissed, content: sheetContent)
    }

    /// The sheet is gone: forget what it measured, tell the caller, then run what the choice that closed it asked for.
    private func dismissed() {
        presentation.reset()
        onDismiss()
        followUp.take()?()
    }

    private var minimumHeight: CGFloat { theme.sizes.bottomSheetMinHeight }

    /// The size the sheet is drawn at: the one asked for, unless the text is too large for a fixed height.
    private var effectiveSize: BottomSheetSize {
        BottomSheetBehavior.effectiveSize(size, isAccessibilityText: dynamicTypeSize.isAccessibilitySize)
    }

    @ViewBuilder
    private func sheetContent() -> some View {
        // Answered for the size asked for now, not the last one an event stored (see `sized`).
        let current = presentation.sized(effectiveSize)
        let detents = current.detents(minimumHeight: minimumHeight)
        sheet()
            .onPreferenceChange(BottomSheetMeasureKey.self) { presentation.contentMeasured($0.total) }
            // The sheet is in the window that is turned or resized, so it learns of the new height even when the view
            // the modifier is attached to does not change size (a button, a row).
            .reportsWindowHeight { presentation.containerMeasured($0) }
            .environment(\.auth0IsInBottomSheet, true)
            .environment(\.auth0BottomSheetIsLocked, isDismissLocked)
            .environment(\.auth0BottomSheetSize, effectiveSize)
            .environment(\.auth0BottomSheetIsKeyboardUp, presentation.isKeyboardUp)
            .environment(\.auth0BottomSheetDismiss, Auth0BottomSheetDismiss { then in
                // A locked sheet stays up mid-request. One that is already going away has taken its follow-up: a
                // second call must not replace it, or leave one behind for the next sheet.
                guard BottomSheetBehavior.acceptsDismiss(isPresented: isPresented,
                                                         isDismissLocked: isDismissLocked) else { return }
                followUp.schedule(then)
                isPresented = false
            })
            .environment(\.screenHeadingFocusRequest, presentation.headingFocusRequest)
            // Until the sheet knows how tall to be, it can't be seen resizing.
            .opacity(current.isReady ? 1 : 0)
            .accessibilityHidden(!current.isReady)
            .reportsKeyboard { presentation.keyboard(isUp: $0) }
            .onAppear { presentation.appeared(size: effectiveSize) }
            // A flow can ask for another size while the sheet stays up.
            .task(id: effectiveSize) { presentation.resized(to: effectiveSize) }
            .presentationDetents(Set(detents.map(\.presentationDetent)), selection: selection)
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled(isDismissLocked)
            .modifier(SheetAppearance(radius: theme.radius.bottomSheet, background: theme.colors.background.sheet))
            .modifier(WindowedSheetSize(height: current.fittedHeight(minimumHeight: minimumHeight),
                                        minimumHeight: minimumHeight, minimumWidth: theme.sizes.bottomSheetMinWidth))
    }

    private var selection: Binding<PresentationDetent> {
        Binding(get: { presentation.sized(effectiveSize).selected(minimumHeight: minimumHeight).presentationDetent },
                set: {
                    presentation.resized(to: effectiveSize)
                    presentation.userMoved(toLargest: $0 == .large, minimumHeight: minimumHeight)
                })
    }
}

private extension BottomSheetDetent {
    var presentationDetent: PresentationDetent {
        switch self {
        case .half: return .medium
        case .tall: return .fraction(BottomSheetBehavior.tallFraction)
        case let .fitted(height): return .height(height)
        case .full: return .large
        }
    }
}

/// The sheet's own look, where the OS lets an app set it (iOS 16.4 and macOS 13.3 added both).
private struct SheetAppearance: ViewModifier {
    let radius: CGFloat
    let background: Color

    func body(content: Content) -> some View {
        if #available(iOS 16.4, macOS 13.3, visionOS 1.0, *) {
            content.presentationCornerRadius(radius).presentationBackground(background)
        } else {
            content
        }
    }
}

/// Where the sheet is a window (macOS, visionOS) the detents are ignored, so its size comes from the content: the
/// height it measured is the least and the preferred height, and on macOS the window has a least width.
private struct WindowedSheetSize: ViewModifier {
    let height: CGFloat?
    let minimumHeight: CGFloat
    let minimumWidth: CGFloat

    func body(content: Content) -> some View {
        #if os(macOS)
        content.frame(minWidth: minimumWidth, minHeight: height ?? minimumHeight, idealHeight: height)
        #elseif os(visionOS)
        content.frame(minHeight: height ?? minimumHeight, idealHeight: height)
        #else
        content
        #endif
    }
}
