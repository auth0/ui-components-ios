import SwiftUI

/// Centered secondary text action, e.g. "Verify another way".
struct FactorTextButton: View {
    let title: Auth0Text
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings

    init(_ title: any Auth0TextConvertible, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title.auth0Text
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button(strings(title), action: action)
            .buttonStyle(.plain)
            .auth0TextStyle(FactorScreenStyle.action)
            .foregroundStyle(theme.colors.text.bold.opacity(isEnabled ? 1 : 0.5))
            .frame(maxWidth: .infinity, minHeight: theme.sizes.tapTarget)
            .contentShape(Rectangle())
            .disabled(!isEnabled)
    }
}
