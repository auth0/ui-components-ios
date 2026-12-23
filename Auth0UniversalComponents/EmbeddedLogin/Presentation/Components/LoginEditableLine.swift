import SwiftUI

/// "Sent to sarah.doe@example.com Edit": a line of text with an "Edit" link inline at its end, so it always follows the
/// text, and the line wraps (Edit with it) instead of truncating when the text is long. A masked value draws its `*`
/// small and top-aligned. VoiceOver reads the text, then Edit as its own button.
struct LoginEditableLine: View {
    let text: String
    /// The word of the link. It is also what VoiceOver says for the button.
    let editTitle: String
    /// The colour of the link. The default is the bold text colour.
    let editColor: Color?
    /// Whether Edit can be used: it is dimmed and does nothing while a request runs.
    let isEditEnabled: Bool
    let onEdit: () -> Void

    @Environment(\.auth0Theme) private var theme

    init(_ text: String, editTitle: String = "Edit", editColor: Color? = nil, isEditEnabled: Bool = true,
         onEdit: @escaping () -> Void) {
        self.text = text
        self.editTitle = editTitle
        self.editColor = editColor
        self.isEditEnabled = isEditEnabled
        self.onEdit = onEdit
    }

    var body: some View {
        let color = (editColor ?? theme.colors.text.bold).opacity(isEditEnabled ? 1 : Auth0ControlOpacity.disabled)
        // A link takes the tint, not the foreground colour, so the Text gets both.
        let editText = Text(Self.editLabel(editTitle, isEnabled: isEditEnabled))
            .font(theme.typography.title.font).foregroundColor(color)

        return MaskedText(text, trailing: Text(verbatim: " ") + editText)
            .auth0TextStyle(theme.typography.body)
            .foregroundStyle(theme.colors.text.regular)
            .tint(color)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                Self.handle(url, onEdit: onEdit) ? .handled : .systemAction
            })
            .accessibilityRepresentation {
                VStack(alignment: .leading) {
                    Text(verbatim: text)
                    Button(editTitle, action: onEdit)
                        .disabled(!isEditEnabled)
                }
            }
    }

    /// The inline Edit's link, handled here and never opened. The same constant marks the link and recognises it.
    static let editURL = URL(string: "auth0-login-line:edit") ?? URL(fileURLWithPath: "/")

    /// "Edit", as a link while it can be used and plain text while it can't.
    static func editLabel(_ title: String, isEnabled: Bool) -> AttributedString {
        var label = AttributedString(title)
        if isEnabled { label.link = editURL }
        return label
    }

    /// What a tapped link does: Edit's own runs `onEdit` and is handled (`true`); any other link is left to the system
    /// (`false`).
    static func handle(_ url: URL, onEdit: () -> Void) -> Bool {
        guard url == editURL else { return false }
        onEdit()
        return true
    }
}

#Preview("Editable line") {
    VStack(alignment: .leading, spacing: 16) {
        LoginEditableLine("We'll send a code to +1 415 555 0123", onEdit: {})
        LoginEditableLine("Sent to a.very.long.address@a-long-company-name.example.com", onEdit: {})
        LoginEditableLine("We'll send a code to +1 415 555 0123", isEditEnabled: false, onEdit: {})
    }
    .padding()
}
