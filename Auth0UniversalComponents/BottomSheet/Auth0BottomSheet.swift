import SwiftUI

/// What the parts of a sheet measure, reported once through one key so the modifier reads one value.
struct BottomSheetMeasureKey: PreferenceKey {
    static let defaultValue = BottomSheetMeasure()
    static func reduce(value: inout BottomSheetMeasure, nextValue: () -> BottomSheetMeasure) {
        value = value.merged(with: nextValue())
    }
}

private extension View {
    /// Reports this view's height as one part of the sheet's measure.
    func reportsBottomSheetHeight(as part: WritableKeyPath<BottomSheetMeasure, CGFloat>) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: BottomSheetMeasureKey.self, value: BottomSheetMeasure(part, proxy.size.height))
        })
    }
}

private extension BottomSheetMeasure {
    /// A measure with one part set and the rest zero.
    init(_ part: WritableKeyPath<BottomSheetMeasure, CGFloat>, _ height: CGFloat) {
        self.init()
        self[keyPath: part] = height
    }
}

/// The close button of a sheet: what VoiceOver says and what it does. Whether it is locked comes from the sheet's one
/// lock (`isDismissLocked` of the modifier), not from a flag of its own.
struct Auth0BottomSheetClose {
    let label: Text
    let action: () -> Void
}

/// The inside of a bottom sheet: an optional close button and a title and subtitle pinned at the top, the caller's
/// content in the middle (it scrolls when it is taller than the sheet), and an optional footer pinned below (a half or
/// tall sheet moves its footer up under the content while the keyboard is up, see ``footer``). Present it with the
/// `auth0BottomSheet` modifier.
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
///
/// While `isDismissLocked` is set on the modifier the close button is dimmed and ignores taps, along with the rows of
/// an ``Auth0BottomSheetOptions``.
struct Auth0BottomSheet<Content: View, Footer: View>: View {
    let title: Text?
    let subtitle: Text?
    let close: Auth0BottomSheetClose?
    let content: Content
    let footer: Footer
    private let hasFooter: Bool

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0BottomSheetIsLocked) private var isLocked
    @Environment(\.auth0BottomSheetDismiss) private var dismiss
    @Environment(\.auth0BottomSheetSize) private var size
    /// A field in this sheet has the keyboard (read once by the modifier).
    @Environment(\.auth0BottomSheetIsKeyboardUp) private var isKeyboardUp

    private init(title: Text?, subtitle: Text?, close: Auth0BottomSheetClose?, content: Content, footer: Footer,
                 hasFooter: Bool) {
        self.title = title
        self.subtitle = subtitle
        self.close = close
        self.content = content
        self.footer = footer
        self.hasFooter = hasFooter
    }

    /// A sheet with a close button and a footer.
    ///
    /// - Parameters:
    ///   - title: The heading. VoiceOver goes to it once the sheet is ready.
    ///   - subtitle: A line or two under the heading.
    ///   - closeLabel: What VoiceOver says for the close button.
    ///   - onClose: The user tapped the close button.
    ///   - content: What the sheet is about. It scrolls when it is taller than the sheet.
    ///   - footer: Pinned at the bottom. On a half or tall sheet, while the keyboard is up, it sits right under the
    ///     content instead, as a pinned footer can stay behind the keyboard there. Its view is replaced when it moves,
    ///     so it must hold no text field and nothing that keeps its own state: a button that shows a spinner from the
    ///     caller's model is fine.
    init(title: Text, subtitle: Text? = nil, closeLabel: Text, onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(title: title, subtitle: subtitle, close: Auth0BottomSheetClose(label: closeLabel, action: onClose),
                  content: content(), footer: footer(), hasFooter: true)
    }

    /// A sheet with no close button, such as a list of choices: swiping down dismisses it. `title` is optional.
    init(title: Text? = nil, subtitle: Text? = nil, @ViewBuilder content: () -> Content,
         @ViewBuilder footer: () -> Footer) {
        self.init(title: title, subtitle: subtitle, close: nil, content: content(), footer: footer(), hasFooter: true)
    }

    fileprivate init(withoutFooter title: Text?, subtitle: Text?, close: Auth0BottomSheetClose?, content: Content)
        where Footer == EmptyView {
        self.init(title: title, subtitle: subtitle, close: close, content: content, footer: EmptyView(),
                  hasFooter: false)
    }

    var body: some View {
        VStack(spacing: 0) {
            if hasTop { top }
            ScrollView {
                VStack(spacing: 0) {
                    content
                        .padding(.horizontal, theme.spacing.lg)
                        .padding(.top, hasTop ? theme.spacing.lg : theme.spacing.md)
                        .padding(.bottom, hasFooter ? 0 : theme.spacing.lg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .reportsBottomSheetHeight(as: \.content)
                    if footerFollowsContent {
                        footer
                            .padding(.horizontal, theme.spacing.lg)
                            .padding(.vertical, theme.spacing.lg)
                    }
                }
            }
            .scrollDismissesKeyboardInteractively()
            .scrollBounceBasedOnSize()
            if hasFooter && !footerFollowsContent {
                footer
                    .padding(.horizontal, theme.spacing.lg)
                    .padding(.top, theme.spacing.md)
                    .padding(.bottom, theme.spacing.lg)
                    .reportsBottomSheetHeight(as: \.footer)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.colors.background.layerTop.ignoresSafeArea())
        .background(GeometryReader { proxy in
            // The bottom safe area belongs to the sheet's height too: a fitted height includes it. The keyboard is not
            // part of it: it comes and goes, and the sheet's height must not.
            Color.clear.preference(key: BottomSheetMeasureKey.self,
                                   value: BottomSheetMeasure(bottomInset: proxy.safeAreaInsets.bottom))
        }
        // On the reader, not on what it draws: the insets it reads are its own.
        .ignoresSafeArea(.keyboard))
        // The escape gesture (two-finger scrub) closes a sheet that has no button of its own, and a locked one stays.
        .accessibilityAction(.escape) { if !isLocked { dismiss() } }
    }

    private var footerFollowsContent: Bool {
        BottomSheetBehavior.footerFollowsContent(size: size, hasFooter: hasFooter, isKeyboardUp: isKeyboardUp)
    }

    private var hasTop: Bool { close != nil || title != nil || subtitle != nil }

    /// The close button and the heading, pinned above the content: at large text sizes or with tall content they
    /// stay in reach instead of scrolling away.
    private var top: some View {
        VStack(alignment: .leading, spacing: theme.spacing.lg) {
            if let close { closeButton(close) }
            header
        }
        .padding(.horizontal, theme.spacing.lg)
        // Without a close button the heading is the first thing under the handle, so it gets room to breathe.
        .padding(.top, close == nil ? theme.spacing.lg : theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .reportsBottomSheetHeight(as: \.header)
    }

    private func closeButton(_ close: Auth0BottomSheetClose) -> some View {
        Button(action: close.action) {
            Image(systemName: "xmark")
                .imageScale(.small)
                .fontWeight(.semibold)
                .foregroundStyle(theme.colors.text.regular)
                .frame(width: theme.sizes.bottomSheetCloseCircle, height: theme.sizes.bottomSheetCloseCircle)
                .background(theme.colors.background.layerBase, in: Circle())
                .frame(width: theme.sizes.tapTarget, height: theme.sizes.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .accessibilityLabel(close.label)
        // A locked button is dimmed to say so, and VoiceOver reads it as dimmed.
        .opacity(isLocked ? Auth0ControlOpacity.disabled : 1)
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
                        .screenHeadingFocus()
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
    init(title: Text, subtitle: Text? = nil, closeLabel: Text, onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.init(withoutFooter: title, subtitle: subtitle,
                  close: Auth0BottomSheetClose(label: closeLabel, action: onClose), content: content())
    }

    /// A sheet with no close button and no footer: a list of choices, dismissed by swiping down.
    init(title: Text? = nil, subtitle: Text? = nil, @ViewBuilder content: () -> Content) {
        self.init(withoutFooter: title, subtitle: subtitle, close: nil, content: content())
    }
}
