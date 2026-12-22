import SwiftUI

/// A symbol shown above a status title: an SF Symbol and the colour to draw it in.
struct StatusIcon {
    let systemName: String
    let color: Color
}

/// Centered title and message with an optional icon and action, for terminal and transient outcomes.
/// Shared by the login's outcome screens and the factor screens.
struct StatusLayout<Action: View>: View {
    let title: Auth0Text
    var message: Auth0Text?
    var icon: StatusIcon?
    /// Scrolls when title, message and actions are taller than the screen (large text, several actions). Content that
    /// fits stays centered as before.
    var scrolls = false
    @ViewBuilder let action: () -> Action

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    init(title: any Auth0TextConvertible, message: (any Auth0TextConvertible)? = nil, icon: StatusIcon? = nil,
         scrolls: Bool = false, @ViewBuilder action: @escaping () -> Action) {
        self.title = title.auth0Text
        self.message = message?.auth0Text
        self.icon = icon
        self.scrolls = scrolls
        self.action = action
    }

    var body: some View {
        if scrolls {
            GeometryReader { proxy in
                ScrollView {
                    content.frame(minHeight: proxy.size.height)
                }
                .scrollBounceBasedOnSize()
            }
        } else {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if let icon {
                Image(systemName: icon.systemName)
                    .font(.system(size: theme.sizes.statusIcon))
                    .foregroundStyle(icon.color)
                    .padding(.bottom, theme.spacing.md)
                    .accessibilityHidden(true)
            }
            Text(strings(title))
                .auth0TextStyle(FactorScreenStyle.title)
                .foregroundStyle(theme.colors.text.bold)
                .accessibilityAddTraits(.isHeader)
                .screenHeadingFocus()
            if let message {
                Text(strings(message))
                    .auth0TextStyle(theme.typography.helper)
                    .foregroundStyle(theme.colors.text.regular)
                    .padding(.top, FactorScreenStyle.outcomeMessageTop)
            }
            action()
                .padding(.top, theme.spacing.md)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, theme.spacing.xl)
        // Sits slightly above center, as in the design.
        .padding(.bottom, theme.spacing.xl)
    }
}

extension StatusLayout where Action == EmptyView {
    /// An outcome with nothing to do next.
    init(title: any Auth0TextConvertible, message: (any Auth0TextConvertible)? = nil, icon: StatusIcon? = nil) {
        self.init(title: title, message: message, icon: icon) { EmptyView() }
    }
}
