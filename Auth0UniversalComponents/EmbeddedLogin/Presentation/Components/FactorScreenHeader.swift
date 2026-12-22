import SwiftUI

/// Title with a wrapping subtitle, as on the factor screens.
struct FactorScreenHeader: View {
    let title: Auth0Text
    let subtitle: Auth0Text?
    let subtitleStyle: Auth0TextStyle?
    let spacing: CGFloat?

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings

    /// `nil` style and spacing use `typography.bodySmall` and `spacing.sm`.
    init(title: any Auth0TextConvertible, subtitle: (any Auth0TextConvertible)? = nil,
         subtitleStyle: Auth0TextStyle? = nil, spacing: CGFloat? = nil) {
        self.title = title.auth0Text
        self.subtitle = subtitle?.auth0Text
        self.subtitleStyle = subtitleStyle
        self.spacing = spacing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing ?? theme.spacing.sm) {
            Text(strings(title))
                .auth0TextStyle(FactorScreenStyle.title)
                .foregroundStyle(theme.colors.text.bold)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(strings(subtitle))
                    .auth0TextStyle(subtitleStyle ?? theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.text.regular)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
