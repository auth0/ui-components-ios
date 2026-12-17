@testable import Auth0UniversalComponents
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif

/// The sheet's tokens: a brand can set each one on the default token types, a theme written before them still
/// compiles and gets a default, and the sheet's own surface keeps its text readable in both appearances.
@MainActor
@Suite struct BottomSheetThemeTests {

    private struct OlderSizes: Auth0SizeTokens {
        var buttonHeight: CGFloat { 48 }
        var inputHeight: CGFloat { 60 }
        var size2xlDimen: CGFloat { 48 }
        var size3xlDimen: CGFloat { 56 }
        var containerSizeLargeDimen: CGFloat { 52 }
        var iconSmall: CGFloat { 16 }
        var iconMedium: CGFloat { 24 }
        var iconLarge: CGFloat { 28 }
    }

    private struct OlderRadius: Auth0RadiusTokens {
        var small: CGFloat { 8 }
        var medium: CGFloat { 12 }
        var inputField: CGFloat { 14 }
        var button: CGFloat { 16 }
        var large: CGFloat { 20 }
        var pill: CGFloat { 24 }
    }

    private struct OlderBackground: Auth0BackgroundColorTokens {
        var primary: SwiftUI.Color { SwiftUI.Color.black }
        var primarySubtle: SwiftUI.Color { SwiftUI.Color.gray }
        var inverse: SwiftUI.Color { SwiftUI.Color.white }
        var accent: SwiftUI.Color { SwiftUI.Color.black }
        var layerTop: SwiftUI.Color { SwiftUI.Color.orange }
        var layerMedium: SwiftUI.Color { SwiftUI.Color.white }
        var layerBase: SwiftUI.Color { SwiftUI.Color.white }
        var error: SwiftUI.Color { SwiftUI.Color.red }
        var errorSubtle: SwiftUI.Color { SwiftUI.Color.red }
        var success: SwiftUI.Color { SwiftUI.Color.green }
        var successSubtle: SwiftUI.Color { SwiftUI.Color.green }
    }

    @Test func theSheetSizesAndRadius_canBeSetOnTheDefaultTokens() {
        let sizes = DefaultAuth0SizeTokens(bottomSheetCloseCircle: 48, bottomSheetMinHeight: 300,
                                           bottomSheetMinWidth: 420)
        let theme = Auth0Theme(radius: DefaultAuth0RadiusTokens(bottomSheet: 32), sizes: sizes)

        #expect(theme.sizes.bottomSheetCloseCircle == 48)
        #expect(theme.sizes.bottomSheetMinHeight == 300)
        #expect(theme.sizes.bottomSheetMinWidth == 420)
        #expect(theme.radius.bottomSheet == 32)
        #expect(theme.radius.large == 20, "the sheet's radius is its own: the floating dialogs keep theirs")
    }

    @Test func theDefaultTokens_haveTheSheetsDefaults() {
        let sizes = DefaultAuth0SizeTokens()
        #expect(sizes.bottomSheetCloseCircle == 40)
        #expect(sizes.bottomSheetMinHeight == 220)
        #expect(sizes.bottomSheetMinWidth == 380)
        #expect(DefaultAuth0RadiusTokens().bottomSheet == 20)
    }

    @Test func aThemeWrittenBeforeTheSheet_getsItsDefaults() {
        #expect(OlderSizes().bottomSheetCloseCircle == 40)
        #expect(OlderSizes().bottomSheetMinHeight == 220)
        #expect(OlderSizes().bottomSheetMinWidth == 380)
        #expect(OlderRadius().bottomSheet == 20)
        #expect(OlderBackground().sheet == SwiftUI.Color.orange,
                "a brand's own top layer is its sheet, until it sets one")
    }

    private struct OlderBorder: Auth0BorderColorTokens {
        var bold: SwiftUI.Color { SwiftUI.Color.pink }
        var regular: SwiftUI.Color { SwiftUI.Color.gray }
        var subtle: SwiftUI.Color { SwiftUI.Color.gray }
        var shadow: SwiftUI.Color { SwiftUI.Color.gray }
    }

    @Test func aBorderThemeWrittenBeforeTheSheetField_getsItsBoldBorder() {
        #expect(OlderBorder().fieldOnSheet == SwiftUI.Color.pink)
    }

    @Test func theSheetFieldBorder_canBeSetOnTheDefaultTokens() {
        #expect(DefaultAuth0BorderColorTokens(fieldOnSheet: SwiftUI.Color.orange).fieldOnSheet == SwiftUI.Color.orange)
    }

    @Test func theSheetSurface_canBeSetOnTheDefaultTokens() {
        #expect(DefaultAuth0BackgroundColorTokens(sheet: SwiftUI.Color.orange).sheet == SwiftUI.Color.orange)
    }

    #if canImport(UIKit)
    private func hex(_ color: SwiftUI.Color, dark: Bool) -> String {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: nil)
        return String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()),
                      Int((blue * 255).rounded()))
    }

    /// WCAG relative luminance of a `#RRGGBB` string.
    private func luminance(_ hex: String) -> Double {
        let channels = stride(from: 1, to: 7, by: 2).map { offset -> Double in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            let value = Double(Int(hex[start..<hex.index(start, offsetBy: 2)], radix: 16) ?? 0) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    private func contrast(_ foreground: String, _ background: String) -> Double {
        let lighter = max(luminance(foreground), luminance(background))
        let darker = min(luminance(foreground), luminance(background))
        return (lighter + 0.05) / (darker + 0.05)
    }

    @Test func inLightMode_theSheetIsTheTopLayer_soNothingChanges() {
        let background = DefaultAuth0ColorTokens().background
        #expect(hex(background.sheet, dark: false) == hex(background.layerTop, dark: false))
        #expect(hex(background.sheet, dark: false) == "#FFFFFF")
        #expect(hex(background.sheet, dark: true) == "#18181B")
    }

    /// Small text needs 4.5:1 (WCAG AA) against the sheet, in both appearances. The close button's glyph is drawn in
    /// `text.regular` too, so it passes the 3:1 a control needs with room to spare.
    @Test func theSheetsText_isReadableOnItsSurface_inBothAppearances() {
        let colors = DefaultAuth0ColorTokens()
        let tokens = [("text.regular", colors.text.regular), ("text.bold", colors.text.bold),
                      ("foreground.error", colors.foreground.error)]
        for (name, token) in tokens {
            for dark in [false, true] {
                let ratio = contrast(hex(token, dark: dark), hex(colors.background.sheet, dark: dark))
                #expect(ratio >= 4.5, "\(name) is \(ratio):1 on the sheet in \(dark ? "dark" : "light") mode")
            }
        }
    }

    /// The idle outline of a field on the sheet needs 3:1 (WCAG 1.4.11, non-text contrast) against the sheet's
    /// surface. The old ones did not: `border.subtle` is transparent in dark mode and `border.shadow` and
    /// `border.regular` are the colour of the old sheet.
    @Test func inDarkMode_theFieldOutlineOnTheSheet_hasEnoughContrast() {
        let colors = DefaultAuth0ColorTokens()
        let outline = hex(colors.border.fieldOnSheet, dark: true)
        let sheet = hex(colors.background.sheet, dark: true)
        #expect(outline == "#FAFAFA")
        #expect(outline == hex(colors.background.inverse, dark: true), "the design system's inverse colour")
        #expect(contrast(outline, sheet) >= 3, "\(contrast(outline, sheet)):1 on the sheet")
        for old in [colors.border.regular, colors.border.shadow] {
            #expect(contrast(hex(old, dark: true), sheet) < 3, "the outline this replaces was too faint")
        }
    }

    /// The light value is the idle outline of the text and phone fields, `border.subtle`. The SDK doesn't read it in
    /// light mode (a field keeps its own outline there), so the sheet looks as before.
    @Test func inLightMode_theFieldOutlineIsTheOldIdleOutline() {
        let border = DefaultAuth0ColorTokens().border
        #expect(hex(border.fieldOnSheet, dark: false) == hex(border.subtle, dark: false))
        #expect(hex(border.fieldOnSheet, dark: false) == "#E4E4E7")
    }
    #endif
}

/// Which outline an input draws: the error one wins, a sheet in dark mode gets the visible one, and anything else
/// keeps what it had.
@Suite struct SheetFieldBorderTests {

    @Test func outsideASheet_theUsualOutlineStays_inBothAppearances() {
        for dark in [false, true] {
            #expect(SheetFieldBorder.choice(isError: false, isInSheet: false, isDark: dark) == .standard)
        }
    }

    @Test func inASheet_inLightMode_theUsualOutlineStays() {
        #expect(SheetFieldBorder.choice(isError: false, isInSheet: true, isDark: false) == .standard)
    }

    @Test func inASheet_inDarkMode_theSheetOutlineIsUsed() {
        #expect(SheetFieldBorder.choice(isError: false, isInSheet: true, isDark: true) == .onSheet)
    }

    @Test func aRejectedInput_keepsItsErrorOutline_everywhere() {
        for sheet in [false, true] {
            for dark in [false, true] {
                #expect(SheetFieldBorder.choice(isError: true, isInSheet: sheet, isDark: dark) == .error)
            }
        }
    }

    @Test func aReadOnlyValue_keepsItsSofterOutline_butAnErrorStillWins() {
        #expect(SheetFieldBorder.choice(isError: false, isReadOnly: true, isInSheet: true, isDark: true) == .standard)
        #expect(SheetFieldBorder.choice(isError: true, isReadOnly: true, isInSheet: true, isDark: true) == .error)
    }
}
