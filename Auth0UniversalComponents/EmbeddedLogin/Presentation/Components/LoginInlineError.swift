import SwiftUI

/// Red helper text beneath a field.
public struct LoginInlineError: View {
    let message: Auth0Text
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    public init(_ message: any Auth0TextConvertible) { self.message = message.auth0Text }

    public var body: some View {
        Text(strings(message))
            .auth0TextStyle(theme.typography.bodySmall)
            .foregroundStyle(theme.colors.loginError)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
