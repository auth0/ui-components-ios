import SwiftUI

/// The outline an input draws, as one answer for every input: the error outline wins, then (in a bottom sheet in dark
/// mode) the sheet outline, then the input's usual one. A read-only value keeps its usual, softer outline: it is not
/// something to type into. Pure, so each case is tested without a view.
enum SheetFieldBorder {

    enum Choice: Equatable {
        /// The input is rejected: its error border, whatever else is true.
        case error
        /// Inside a sheet in dark mode, where the usual outlines fade into the sheet's surface: `border.fieldOnSheet`.
        case onSheet
        /// Everywhere else, including a sheet in light mode: whatever the input drew before.
        case standard
    }

    static func choice(isError: Bool, isReadOnly: Bool = false, isInSheet: Bool, isDark: Bool) -> Choice {
        if isError { return .error }
        return isInSheet && isDark && !isReadOnly ? .onSheet : .standard
    }
}

/// Reads whether the input is in a sheet and in dark mode, and picks its idle outline and focus ring. Declare it as a
/// property of the input.
struct SheetFieldBorderStyle: DynamicProperty {
    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0IsInBottomSheet) private var isInSheet
    @Environment(\.colorScheme) private var colorScheme

    /// The idle outline: `standard` is what the input uses outside a sheet, `error` what it uses when rejected.
    func outline(isError: Bool = false, isReadOnly: Bool = false, error: Color = .clear, standard: Color) -> Color {
        switch SheetFieldBorder.choice(isError: isError, isReadOnly: isReadOnly, isInSheet: isInSheet,
                                       isDark: colorScheme == .dark) {
        case .error: return error
        case .onSheet: return theme.colors.border.fieldOnSheet
        case .standard: return standard
        }
    }

    /// The ring around the input that has focus (never shown for a rejected one).
    func focusRing(standard: Color) -> Color {
        outline(standard: standard)
    }
}
