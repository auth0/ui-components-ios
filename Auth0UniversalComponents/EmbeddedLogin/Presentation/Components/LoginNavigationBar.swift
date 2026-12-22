import SwiftUI

/// Top bar with a back arrow and, when it has one, a centered title.
public struct LoginNavigationBar: View {
    let title: Auth0Text?
    let isBackEnabled: Bool
    let onBack: (() -> Void)?

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    /// - Parameter title: `nil` leaves the bar with only its back arrow.
    public init(title: (any Auth0TextConvertible)? = Auth0Text.login.navigation.title, isBackEnabled: Bool = true,
                onBack: (() -> Void)? = nil) {
        self.title = title?.auth0Text
        self.isBackEnabled = isBackEnabled
        self.onBack = onBack
    }

    public var body: some View {
        ZStack {
            if let title {
                Text(strings(title))
                    .auth0TextStyle(theme.typography.title)
                    .foregroundStyle(theme.colors.text.bold)
            }
            if let onBack {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "arrow.backward")
                            .font(.system(size: theme.sizes.navigationIcon, weight: .regular))
                            .foregroundStyle(theme.colors.text.bold)
                            .frame(width: theme.sizes.tapTarget, height: theme.sizes.tapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!isBackEnabled)
                    .opacity(isBackEnabled ? 1 : 0.4)
                    .accessibilityLabel(strings(.common.back))
                    Spacer()
                }
            }
        }
        .frame(height: theme.sizes.tapTarget)
        .padding(.horizontal, theme.spacing.xs)
    }
}
