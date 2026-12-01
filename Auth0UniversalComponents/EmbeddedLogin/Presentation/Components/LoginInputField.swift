import SwiftUI

/// Rounded input container. `isInvalid` switches to the error treatment (pink fill, red text). `isReadOnly` shows it
/// with a lighter surface, muted text and no shadow, for a value that can't be changed.
public struct LoginInputField<Content: View, Trailing: View>: View {
    let isInvalid: Bool
    let isReadOnly: Bool
    let content: () -> Content
    let trailing: () -> Trailing

    @Environment(\.auth0Theme) private var theme

    public init(isInvalid: Bool = false,
                isReadOnly: Bool = false,
                @ViewBuilder content: @escaping () -> Content,
                @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.isInvalid = isInvalid
        self.isReadOnly = isReadOnly
        self.content = content
        self.trailing = trailing
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.radius.inputField, style: .continuous)
        HStack(spacing: theme.spacing.sm) {
            content()
                .auth0TextStyle(theme.typography.label)
                .foregroundStyle(contentColor)
                .tint(isInvalid ? theme.colors.loginError : theme.colors.background.primary)
            trailing()
        }
        .padding(.horizontal, theme.spacing.md)
        .frame(height: theme.sizes.size3xlDimen)
        .background(surfaceColor, in: shape)
        .overlay(shape.strokeBorder(isInvalid ? theme.colors.errorBorder : theme.colors.border.subtle,
                                       lineWidth: theme.sizes.borderWidth))
        .softRing(isInvalid, cornerRadius: theme.radius.inputField, color: theme.colors.errorRing,
                   width: theme.sizes.errorRingWidth, overhang: theme.sizes.errorRingWidth - theme.sizes.borderWidth)
        .shadow(color: .black.opacity(isInvalid || isReadOnly ? 0 : 0.05), radius: 6, x: 0, y: 2)
    }

    /// Muted like placeholder text when read-only, so it looks switched off next to the fields that can be edited.
    private var contentColor: Color {
        if isInvalid { return theme.colors.loginError }
        return isReadOnly ? theme.colors.text.disabled : theme.colors.text.bold
    }

    /// A read-only field sits one layer back from the editable ones, which use the top layer.
    private var surfaceColor: Color {
        if isInvalid { return theme.colors.background.errorSubtle }
        return isReadOnly ? theme.colors.background.layerMedium : theme.colors.background.layerTop
    }
}
