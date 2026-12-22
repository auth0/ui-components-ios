import SwiftUI

/// Label above a field.
public struct LoginFieldLabel: View {
    let text: Auth0Text
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    public init(_ text: any Auth0TextConvertible) { self.text = text.auth0Text }

    public var body: some View {
        Text(strings(text))
            .auth0TextStyle(theme.typography.label)
            .foregroundStyle(theme.colors.text.bold)
            .padding(.bottom, theme.spacing.md)
    }
}
