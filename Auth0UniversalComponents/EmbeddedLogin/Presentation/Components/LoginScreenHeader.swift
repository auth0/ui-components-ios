import SwiftUI

/// Screen title with an optional subtitle and "Edit" action. A masked subtitle (`From (4**)***-*900`) draws its `*`
/// smaller and top-aligned. The subtitle keeps to one line unless `subtitleLineLimit` says otherwise (`nil` wraps);
/// with Edit, which sits inline at its end, it always wraps, so a long address never pushes Edit off the line.
public struct LoginScreenHeader: View {
    let title: Auth0Text
    let subtitle: Auth0Text?
    let subtitleLineLimit: Int?
    let isEditEnabled: Bool
    let onEdit: (() -> Void)?
    let editColor: Color?

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    /// - Parameter editColor: The colour of "Edit". The default is the bold text colour.
    public init(title: any Auth0TextConvertible, subtitle: (any Auth0TextConvertible)? = nil,
                subtitleLineLimit: Int? = 1, isEditEnabled: Bool = true,
                onEdit: (() -> Void)? = nil, editColor: Color? = nil) {
        self.title = title.auth0Text
        self.subtitle = subtitle?.auth0Text
        self.subtitleLineLimit = subtitleLineLimit
        self.isEditEnabled = isEditEnabled
        self.onEdit = onEdit
        self.editColor = editColor
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text(strings(title))
                .auth0TextStyle(theme.typography.body)
                .foregroundStyle(theme.colors.text.bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .screenHeadingFocus()

            if let subtitle {
                if let onEdit {
                    editableSubtitle(strings(subtitle), onEdit: onEdit)
                } else {
                    MaskedText(strings(subtitle))
                        .auth0TextStyle(theme.typography.body)
                        .foregroundStyle(theme.colors.text.regular)
                        .lineLimit(subtitleLineLimit)
                        .truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, strings(subtitle) == nil ? 36 : theme.spacing.xxxl)
    }

    /// "Sent to sarah.doe@example.com Edit": Edit is an inline link at the end of the subtitle, so it always follows
    /// the address, and the line wraps (Edit with it) instead of truncating when the address is long. VoiceOver reads
    /// the subtitle, then Edit as its own button, as before.
    private func editableSubtitle(_ subtitle: String, onEdit: @escaping () -> Void) -> some View {
        let color = (editColor ?? theme.colors.text.bold).opacity(isEditEnabled ? 1 : 0.4)
        var edit = AttributedString(strings(.common.edit))
        if isEditEnabled { edit.link = Self.editURL }
        // A link takes the tint, not the foreground colour, so the Text gets both.
        let editText = Text(edit).font(theme.typography.title.font).foregroundColor(color)

        return MaskedText(subtitle, trailing: Text(verbatim: " ") + editText)
            .auth0TextStyle(theme.typography.body)
            .foregroundStyle(theme.colors.text.regular)
            .tint(color)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                guard url == Self.editURL else { return .systemAction }
                onEdit()
                return .handled
            })
            .accessibilityRepresentation {
                VStack(alignment: .leading) {
                    Text(verbatim: subtitle)
                    Button(strings(.common.edit), action: onEdit)
                        .disabled(!isEditEnabled)
                }
            }
    }

    /// The inline Edit's link, handled here and never opened.
    private static let editURL = URL(string: "auth0-login-header:edit")!
}
