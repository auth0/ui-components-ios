import SwiftUI

/// A check mark and "Verified", at the end of a field that holds something already confirmed. Part of its field's
/// one accessibility element, so it is hidden from VoiceOver on its own.
struct LoginVerifiedMark: View {
    @Environment(\.auth0Theme) private var theme

    var body: some View {
        HStack(spacing: theme.spacing.xs) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: theme.sizes.iconSmall))
                .foregroundStyle(theme.colors.foreground.success)
            Text("Verified")
                .auth0TextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.text.regular)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

#Preview {
    LoginInputField {
        Text("sarah.doe@example.com")
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
    } trailing: {
        LoginVerifiedMark()
    }
    .padding()
}
