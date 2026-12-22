import SwiftUI

/// A centred text action in the link colour, under a screen's main button, for a quieter way on (e.g. "Continue without
/// password"). No border or fill, but the main button's size and text: as tall, in the same style, so the two read as a
/// pair. It sends a request, so while `isLoading` a gray spinner takes the place of the title and the button keeps its
/// size.
struct LoginTextActionButton: View {
    let title: Auth0Text
    /// What VoiceOver adds after the title. `nil` adds nothing.
    let hint: Auth0Text?
    let isLoading: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    init(_ title: any Auth0TextConvertible, hint: (any Auth0TextConvertible)? = nil, isLoading: Bool = false,
         isEnabled: Bool = true,
         action: @escaping () -> Void) {
        self.title = title.auth0Text
        self.hint = hint?.auth0Text
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button {
            if !isLoading { action() }
        } label: {
            Text(strings(title))
                .auth0TextStyle(theme.typography.label)
                .foregroundStyle(theme.colors.foreground.linkPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isLoading ? 0 : 1)
                .overlay {
                    if isLoading { Auth0Loader(tintColor: theme.colors.text.regular) }
                }
                // The insets and height of `LoginPrimaryButton`, so the two match at every text size.
                .padding(.vertical, theme.spacing.xs)
                .padding(.horizontal, theme.spacing.xs)
                .frame(maxWidth: .infinity, minHeight: theme.sizes.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(strings(title))
        .accessibilityValue(isLoading ? strings(.common.loading) : "")
        .accessibilityHint(strings(hint) ?? "")
        // The busy button isn't disabled (its action ignores taps while loading), so its spinner isn't dimmed.
        .disabled(!isEnabled && !isLoading)
        .opacity(isEnabled || isLoading ? 1 : 0.5)
    }
}

#Preview {
    VStack {
        LoginTextActionButton("Continue without password") {}
        LoginTextActionButton("Continue without password", isEnabled: false) {}
        LoginTextActionButton("Continue without password", isLoading: true, isEnabled: false) {}
    }
    .padding()
}
