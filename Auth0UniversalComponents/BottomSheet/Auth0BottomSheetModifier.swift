import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension View {

    /// Presents a bottom sheet as tall as its content, up to nearly the whole screen.
    ///
    /// The sheet is the system's own, so dragging, the keyboard and VoiceOver behave as users expect. It grows to its
    /// largest height while the keyboard is up, so the field and the button stay in view. On macOS and visionOS, where
    /// there is no bottom sheet, the system shows its standard sheet.
    ///
    /// - Parameters:
    ///   - isPresented: Whether the sheet is up. Dragging it down sets this to `false`.
    ///   - isDismissLocked: True while a request runs: dragging down and tapping outside do nothing.
    ///   - onDismiss: Called after the sheet goes away, however it went.
    ///   - content: Usually an ``Auth0BottomSheet``.
    func auth0BottomSheet<Sheet: View>(isPresented: Binding<Bool>, isDismissLocked: Bool = false,
                                       onDismiss: @escaping () -> Void = {},
                                       @ViewBuilder content: @escaping () -> Sheet) -> some View {
        modifier(Auth0BottomSheetModifier(isPresented: isPresented, isDismissLocked: isDismissLocked,
                                          onDismiss: onDismiss, sheet: content))
    }
}

private struct ContainerHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct Auth0BottomSheetModifier<Sheet: View>: ViewModifier {
    @Binding var isPresented: Bool
    let isDismissLocked: Bool
    let onDismiss: () -> Void
    let sheet: () -> Sheet

    @Environment(\.auth0Theme) private var theme
    @State private var contentHeight: CGFloat = 0
    @State private var containerHeight: CGFloat = 0
    /// The sheet is at its largest height: because the keyboard is up, or because the user dragged it there.
    @State private var isExpanded = false

    func body(content: Content) -> some View {
        content
            .background(GeometryReader { proxy in
                let insets = proxy.safeAreaInsets
                Color.clear.preference(key: ContainerHeightKey.self,
                                       value: proxy.size.height + insets.top + insets.bottom)
            })
            .onPreferenceChange(ContainerHeightKey.self) { containerHeight = $0 }
            .sheet(isPresented: $isPresented, onDismiss: {
                isExpanded = false
                onDismiss()
            }, content: sheetContent)
    }

    @ViewBuilder
    private func sheetContent() -> some View {
        sheet()
            .onPreferenceChange(BottomSheetHeightKey.self) { contentHeight = $0 }
            .presentationDetents(Set(detents), selection: selection)
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled(!BottomSheetBehavior.canDismiss(isDismissLocked: isDismissLocked))
            .modifier(SheetAppearance(radius: theme.radius.large, background: theme.colors.background.layerTop))
            .keyboardExpandsSheet($isExpanded)
            #if os(macOS)
            .frame(minWidth: 380)
            #endif
    }

    private var layout: BottomSheetLayout {
        BottomSheetBehavior.layout(contentHeight: contentHeight, containerHeight: containerHeight)
    }

    /// The heights the user can rest the sheet at, smallest first.
    private var detents: [PresentationDetent] {
        switch layout {
        case .unmeasured: return [.medium, .large]
        case let .fitted(height): return [.height(height), .large]
        case .full: return [.large]
        }
    }

    private var selection: Binding<PresentationDetent> {
        Binding(get: { isExpanded ? .large : (detents.first ?? .large) },
                set: { isExpanded = ($0 == .large) })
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

private extension View {
    /// Puts the sheet at its largest height while the keyboard is up, and back when it goes. Where there is no
    /// on-screen keyboard (macOS) the sheet is left alone.
    @ViewBuilder
    func keyboardExpandsSheet(_ isExpanded: Binding<Bool>) -> some View {
        #if canImport(UIKit)
        self
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isExpanded.wrappedValue = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isExpanded.wrappedValue = false
            }
        #else
        self
        #endif
    }
}
