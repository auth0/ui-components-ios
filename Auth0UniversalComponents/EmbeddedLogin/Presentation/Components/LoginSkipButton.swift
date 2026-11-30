import SwiftUI

/// "Skip for now": a centered text action in the link colour, under a screen's main button. It leaves out what the
/// screen asks for, so it is off while a request is on its way. While `isLoading` a spinner takes the place of the
/// title, and the button keeps its size.
struct LoginSkipButton: View {
    let title: String
    /// What VoiceOver adds after the title, e.g. "Continues without the phone number". `nil` adds nothing.
    let hint: String?
    let isLoading: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.auth0Theme) private var theme

    init(_ title: String = "Skip for now", hint: String? = nil, isLoading: Bool = false, isEnabled: Bool = true,
         action: @escaping () -> Void) {
        self.title = title
        self.hint = hint
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button {
            if !isLoading { action() }
        } label: {
            Text(title)
                .auth0TextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.foreground.linkPrimary)
                .opacity(isLoading ? 0 : 1)
                .overlay {
                    if isLoading { Auth0Loader(tintColor: theme.colors.foreground.linkPrimary) }
                }
                .frame(maxWidth: .infinity, minHeight: theme.sizes.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isLoading ? "Loading" : "")
        .accessibilityHint(hint ?? "")
        // The busy button isn't disabled (its action ignores taps while loading), so the spinner isn't dimmed with it.
        .disabled(!isEnabled && !isLoading)
        .opacity(isEnabled || isLoading ? 1 : 0.5)
    }
}

#Preview {
    VStack {
        LoginSkipButton {}
        LoginSkipButton(isEnabled: false) {}
        LoginSkipButton(hint: "Continues without the phone number") {}
        LoginSkipButton(isLoading: true, isEnabled: false) {}
    }
    .padding()
}
