import SwiftUI

/// A hairline with a word in the middle ("OR"), between the primary way to continue and the others.
struct LoginMethodDivider: View {
    let text: Auth0Text

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings

    init(_ text: any Auth0TextConvertible = Auth0Text.login.divider.or) {
        self.text = text.auth0Text
    }

    var body: some View {
        HStack(spacing: theme.spacing.md) {
            line
            Text(strings(text))
                .auth0TextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.text.regular)
                .fixedSize()
            line
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var line: some View {
        Rectangle()
            .fill(theme.colors.border.regular)
            .frame(maxWidth: .infinity)
            .frame(height: theme.sizes.borderWidth)
            .accessibilityHidden(true)
    }
}

#Preview {
    LoginMethodDivider()
        .padding()
}
