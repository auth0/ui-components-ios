import SwiftUI

/// Rounded input container. `isInvalid` switches to the error treatment (pink fill and red border; the text stays
/// readable on it). `isReadOnly` shows it with a lighter surface, softer text and no shadow, for a value that can't
/// be changed.
public struct LoginInputField<Content: View, Trailing: View>: View {
    let isInvalid: Bool
    let isReadOnly: Bool
    let content: () -> Content
    let trailing: () -> Trailing

    @Environment(\.auth0Theme) private var theme
    private var border = SheetFieldBorderStyle()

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
        .padding(.vertical, theme.spacing.xs)
        // Grows with large text instead of clipping it.
        .frame(minHeight: theme.sizes.size3xlDimen)
        .background(surfaceColor, in: shape)
        .overlay(shape.strokeBorder(border.outline(isError: isInvalid,
                                                   error: theme.colors.errorBorder,
                                                   standard: theme.colors.border.subtle),
                                    lineWidth: theme.sizes.borderWidth))
        .softRing(isInvalid, cornerRadius: theme.radius.inputField, color: theme.colors.errorRing,
                   width: theme.sizes.errorRingWidth, overhang: theme.sizes.errorRingWidth - theme.sizes.borderWidth)
        .shadow(color: .black.opacity(isInvalid || isReadOnly ? 0 : 0.05), radius: 6, x: 0, y: 2)
    }

    /// The error is carried by the fill, the border and the message, not the text: red text on the pink fill is too
    /// faint to read in dark mode. A read-only value is softer than the ones that can be edited but still readable
    /// (it is what the user verified).
    private var contentColor: Color {
        if isInvalid { return theme.colors.text.bold }
        return isReadOnly ? theme.colors.text.regular : theme.colors.text.bold
    }

    /// A read-only field sits one layer back from the editable ones, which use the top layer. On a dark sheet every
    /// field, read-only or not, gets the sheet's fill and outline, so it stands out from the sheet.
    private var surfaceColor: Color {
        if isInvalid { return theme.colors.background.errorSubtle }
        return border.fill(standard: isReadOnly ? theme.colors.background.layerMedium
                                                : theme.colors.background.layerTop)
    }
}
