import SwiftUI

/// What a sheet needs in height: its scrolling part, its footer and the bottom safe area, summed.
struct BottomSheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

private extension View {
    /// Reports this view's height, so the sheet can be as tall as its content.
    func reportsBottomSheetHeight() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: BottomSheetHeightKey.self, value: proxy.size.height)
        })
    }
}

/// The close button of a sheet: what VoiceOver says, whether it is locked, and what it does.
struct Auth0BottomSheetClose {
    let label: Text
    /// True while a request runs: the button stays in place, dimmed, and ignores taps.
    var isDisabled = false
    let action: () -> Void
}

/// The inside of a bottom sheet: an optional close button, a title and subtitle, the caller's content, and an optional
/// footer pinned below. Present it with the `auth0BottomSheet` modifier.
///
/// It knows no flow, no factor and no Auth0, and holds no words: the caller passes every piece of text, so each one
/// comes from the caller's own catalog. Pick the initializer that has the parts the sheet needs:
///
/// ```swift
/// // A form: close button, content that scrolls, a button pinned at the bottom.
/// Auth0BottomSheet(title: Text("Enter your phone number"), closeLabel: Text("Close"), onClose: close) {
///     phoneField
/// } footer: {
///     LoginPrimaryButton("Continue", isLoading: isSending) { send() }
/// }
///
/// // A list of choices: no close button (swiping down dismisses), no footer.
/// Auth0BottomSheet(title: Text("Try another way")) {
///     Auth0BottomSheetOptions(options)
/// }
/// ```
struct Auth0BottomSheet<Content: View, Footer: View>: View {
    let title: Text?
    let subtitle: Text?
    let close: Auth0BottomSheetClose?
    let content: Content
    let footer: Footer

    @Environment(\.auth0Theme) private var theme
    @AccessibilityFocusState private var isTitleFocused: Bool

    private init(title: Text?, subtitle: Text?, close: Auth0BottomSheetClose?, content: Content, footer: Footer) {
        self.title = title
        self.subtitle = subtitle
        self.close = close
        self.content = content
        self.footer = footer
    }

    /// A sheet with a close button and a footer.
    ///
    /// - Parameters:
    ///   - title: The heading. VoiceOver goes to it when the sheet comes up.
    ///   - subtitle: A line or two under the heading.
    ///   - closeLabel: What VoiceOver says for the close button.
    ///   - isCloseDisabled: True while a request runs: the button stays in place and ignores taps.
    ///   - onClose: The user tapped the close button.
    ///   - content: What the sheet is about. It scrolls when it is taller than the sheet.
    ///   - footer: Pinned under the content, above the keyboard.
    init(title: Text, subtitle: Text? = nil, closeLabel: Text, isCloseDisabled: Bool = false,
         onClose: @escaping () -> Void, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(title: title, subtitle: subtitle,
                  close: Auth0BottomSheetClose(label: closeLabel, isDisabled: isCloseDisabled, action: onClose),
                  content: content(), footer: footer())
    }

    /// A sheet with no close button, such as a list of choices: swiping down dismisses it. `title` is optional.
    init(title: Text? = nil, subtitle: Text? = nil, @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer) {
        self.init(title: title, subtitle: subtitle, close: nil, content: content(), footer: footer())
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    if let close { closeButton(close) }
                    header
                    content
                }
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .reportsBottomSheetHeight()
            }
            .dismissesKeyboardOnScroll()
            footer
                .padding(.horizontal, theme.spacing.lg)
                .padding(.top, theme.spacing.md)
                .padding(.bottom, theme.spacing.lg)
                .reportsBottomSheetHeight()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.background.layerTop.ignoresSafeArea())
        .background(GeometryReader { proxy in
            // The bottom safe area belongs to the sheet's height too: a fitted height includes it.
            Color.clear.preference(key: BottomSheetHeightKey.self, value: proxy.safeAreaInsets.bottom)
        })
        .onAppear { isTitleFocused = title != nil }
    }

    private func closeButton(_ close: Auth0BottomSheetClose) -> some View {
        Button(action: close.action) {
            Image(systemName: "xmark")
                .imageScale(.small)
                .fontWeight(.semibold)
                .foregroundStyle(theme.colors.text.regular)
                .frame(width: BottomSheetBehavior.closeCircleSize, height: BottomSheetBehavior.closeCircleSize)
                .background(theme.colors.background.layerBase, in: Circle())
                .frame(width: BottomSheetBehavior.closeTargetSize, height: BottomSheetBehavior.closeTargetSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(close.isDisabled)
        .accessibilityLabel(close.label)
        // A locked button is dimmed to say so, and VoiceOver reads it as dimmed.
        .opacity(close.isDisabled ? BottomSheetBehavior.lockedOpacity : 1)
    }

    @ViewBuilder
    private var header: some View {
        if title != nil || subtitle != nil {
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                if let title {
                    title
                        .auth0TextStyle(theme.typography.titleLarge)
                        .foregroundStyle(theme.colors.text.bold)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($isTitleFocused)
                }
                if let subtitle {
                    subtitle
                        .auth0TextStyle(theme.typography.body)
                        .foregroundStyle(theme.colors.text.regular)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension Auth0BottomSheet where Footer == EmptyView {
    /// A sheet with a close button and no footer.
    init(title: Text, subtitle: Text? = nil, closeLabel: Text, isCloseDisabled: Bool = false,
         onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, closeLabel: closeLabel, isCloseDisabled: isCloseDisabled,
                  onClose: onClose, content: content, footer: { EmptyView() })
    }

    /// A sheet with no close button and no footer: a list of choices, dismissed by swiping down.
    init(title: Text? = nil, subtitle: Text? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, content: content, footer: { EmptyView() })
    }
}

private extension View {
    /// Dragging the content down puts the keyboard away. visionOS has no such setting.
    @ViewBuilder
    func dismissesKeyboardOnScroll() -> some View {
        #if os(visionOS)
        self
        #else
        scrollDismissesKeyboard(.interactively)
        #endif
    }
}
