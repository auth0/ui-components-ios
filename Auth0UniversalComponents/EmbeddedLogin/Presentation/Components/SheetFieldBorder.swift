import SwiftUI

/// How an input looks, as one answer for every input: the error look wins, then (on a dark bottom sheet) the sheet look,
/// then the input's usual one. The sheet look is the base layer for the fill, the bold border for the outline and the
/// regular text colour for the focus ring: on a dark sheet (`layerTop`) the usual fill and outlines melt into the
/// surface. Pure, so each case is tested without a view.
enum SheetFieldBorder {

    enum Choice: Equatable {
        /// The input is rejected: its error border, whatever else is true.
        case error
        /// Inside a dark sheet: `background.layerBase` fill, `border.bold` outline, `text.regular` focus ring.
        case onSheet
        /// Everywhere else, including a light sheet: whatever the input drew before.
        case standard
    }

    static func choice(isError: Bool, isInSheet: Bool, isDark: Bool) -> Choice {
        if isError { return .error }
        return isInSheet && isDark ? .onSheet : .standard
    }

    /// Whether a surface of this relative luminance (0 black, 1 white, in linear light) is dark. Decided from the
    /// sheet's own colour, not the system appearance: a theme can be dark while the device is light.
    static func isDark(luminance: Float) -> Bool {
        luminance < 0.18
    }
}

/// Reads whether the input is in a dark sheet, and picks its fill, idle outline and focus ring. Declare it as a
/// property of the input.
struct SheetFieldBorderStyle: DynamicProperty {
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0IsInBottomSheet) private var isInSheet
    @Environment(\.self) private var environment

    private var isDark: Bool {
        let sheet = theme.colors.background.sheet.resolve(in: environment)
        let luminance = 0.2126 * sheet.linearRed + 0.7152 * sheet.linearGreen + 0.0722 * sheet.linearBlue
        return SheetFieldBorder.isDark(luminance: luminance)
    }

    private func choice(isError: Bool = false) -> SheetFieldBorder.Choice {
        SheetFieldBorder.choice(isError: isError, isInSheet: isInSheet, isDark: isInSheet && isDark)
    }

    /// The idle outline: `standard` is what the input uses outside a sheet, `error` what it uses when rejected.
    func outline(isError: Bool = false, error: Color = .clear, standard: Color) -> Color {
        switch choice(isError: isError) {
        case .error: return error
        case .onSheet: return theme.colors.border.bold
        case .standard: return standard
        }
    }

    /// The fill: `standard` is what the input uses outside a sheet, and what a rejected one keeps (the caller
    /// chooses it).
    func fill(isError: Bool = false, standard: Color) -> Color {
        switch choice(isError: isError) {
        case .onSheet: return theme.colors.background.layerBase
        case .error, .standard: return standard
        }
    }

    /// The ring around the input that has focus (never shown for a rejected one).
    func focusRing(standard: Color) -> Color {
        switch choice() {
        case .onSheet: return theme.colors.text.regular
        case .error, .standard: return standard
        }
    }
}
