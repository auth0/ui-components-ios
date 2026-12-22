import SwiftUI

/// Full-width primary button with an in-place loader. It grows with large text instead of clipping its title.
public struct LoginPrimaryButton: View {
    let title: Auth0Text
    /// Decorative, before the title (e.g. the passkey symbol): VoiceOver reads only the title. Drawn in the title's
    /// colour, as tall as `LoginSecondaryButton`'s icons.
    let icon: Image?
    let isLoading: Bool
    let isEnabled: Bool
    let action: () -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    public init(_ title: any Auth0TextConvertible, isLoading: Bool = false, isEnabled: Bool = true,
                action: @escaping () -> Void) {
        self.init(title, icon: nil, isLoading: isLoading, isEnabled: isEnabled, action: action)
    }

    init(_ title: any Auth0TextConvertible, icon: Image?, isLoading: Bool = false, isEnabled: Bool = true,
         action: @escaping () -> Void) {
        self.title = title.auth0Text
        self.icon = icon
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius.inputField, style: .continuous)
        Button {
            if !isLoading { action() }
        } label: {
            // The title always sizes the button, hidden while loading; the loader sits over it, so the button keeps
            // its size when the loader appears.
            HStack(spacing: theme.spacing.xs) {
                if let icon {
                    icon
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(height: LoginSecondaryButton.iconHeight)
                        .accessibilityHidden(true)
                }
                Text(strings(title))
                    .auth0TextStyle(theme.typography.label)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(theme.colors.text.onPrimary)
            .opacity(isLoading ? 0 : 1)
            .overlay {
                if isLoading { Auth0Loader(tintColor: theme.colors.text.onPrimary) }
            }
            // At least a tap target tall, and taller when large text wraps the title, so it never spills out.
            .padding(.vertical, theme.spacing.xs)
            .padding(.horizontal, theme.spacing.xs)
            .frame(maxWidth: .infinity, minHeight: theme.sizes.tapTarget)
            .background(fill, in: shape)
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.04)],
                                               startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(theme.colors.background.primary.opacity(isLoading ? 0 : 1),
                                       lineWidth: theme.sizes.borderWidth))
            .shadow(color: .black.opacity(isEnabled && !isLoading ? 0.12 : 0), radius: 4, x: 0, y: 2)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(strings(title))
        .accessibilityValue(isLoading ? strings(.common.loading) : "")
        .disabled(!isEnabled || isLoading)
        .opacity(isEnabled || isLoading ? 1 : Auth0ControlOpacity.disabled)
    }

    private var fill: Color {
        isLoading ? theme.colors.background.primary.opacity(0.7) : theme.colors.background.primary
    }
}
