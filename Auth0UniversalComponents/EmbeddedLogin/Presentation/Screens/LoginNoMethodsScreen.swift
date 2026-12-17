import SwiftUI

/// Discovery returned nothing this flow can drive. `onBack` defaults to dismissing.
public struct LoginNoMethodsScreen: View {
    let onBack: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    public init(onBack: (() -> Void)? = nil) { self.onBack = onBack }

    public var body: some View {
        StatusLayout(
            title: strings("login.noMethods.title"),
            message: strings("login.noMethods.message"),
            icon: StatusIcon(systemName: "nosign", color: theme.colors.text.regular)
        ) {
            LoginPrimaryButton(strings("login.noMethods.goBack")) { (onBack ?? { dismiss() })() }
        }
    }
}

#Preview("No methods") { LoginNoMethodsScreen() }
