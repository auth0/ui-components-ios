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

    @Test func theSheetSurface_canBeSetOnTheDefaultTokens() {
        #expect(DefaultAuth0BackgroundColorTokens(sheet: SwiftUI.Color.orange).sheet == SwiftUI.Color.orange)
    }

    /// A theme that sets `layerTop` by hand (the sample app's Dark theme) gets a sheet of that colour, not a colour
    /// that follows the device's appearance.
    @Test func theSheetSurface_isTheTopLayerUnlessABrandSetsOne() {
        let tokens = DefaultAuth0BackgroundColorTokens(layerTop: SwiftUI.Color.pink)
        #expect(tokens.sheet == SwiftUI.Color.pink)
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

    @Test func theSheet_isTheTopLayer_inBothAppearances() {
        let background = DefaultAuth0ColorTokens().background
        for dark in [false, true] {
            #expect(hex(background.sheet, dark: dark) == hex(background.layerTop, dark: dark))
        }
        #expect(hex(background.sheet, dark: false) == "#FFFFFF")
        #expect(hex(background.sheet, dark: true) == "#3F3F46")
    }

    /// The sheet's heading and body (`text.bold`) read at 4.5:1 (WCAG AA) on the top layer in both appearances. The
    /// lighter `text.regular` and `foreground.error` do not in dark mode (about 4.1:1 and 3.5:1 on #3F3F46); the
    /// sheet's old darker surface was for them. Recorded, not hidden.
    @Test func theSheetsHeadingAndBody_areReadableOnItsSurface_inBothAppearances() {
        let colors = DefaultAuth0ColorTokens()
        for dark in [false, true] {
            let ratio = contrast(hex(colors.text.bold, dark: dark), hex(colors.background.sheet, dark: dark))
            #expect(ratio >= 4.5, "text.bold is \(ratio):1 on the sheet in \(dark ? "dark" : "light") mode")
        }
    }

    @Test func inDarkMode_regularTextAndErrorText_onTheSheet_areBelowAA_asKnown() {
        let colors = DefaultAuth0ColorTokens()
        let sheet = hex(colors.background.sheet, dark: true)
        #expect(contrast(hex(colors.text.regular, dark: true), sheet) > 4)
        #expect(contrast(hex(colors.foreground.error, dark: true), sheet) > 3)
    }

    /// On a dark sheet a field is filled with the base layer and outlined in the bold border, so it stands out from
    /// the sheet (the top layer, which is also `border.regular`; `border.subtle` is transparent).
    @Test func inDarkMode_aFieldOnTheSheet_isTheBaseLayerWithTheBoldOutline() {
        let colors = DefaultAuth0ColorTokens()
        let fill = hex(colors.background.layerBase, dark: true)
        let outline = hex(colors.border.bold, dark: true)
        let focus = hex(colors.text.regular, dark: true)
        #expect(fill == "#09090B")
        #expect(outline == "#71717A")
        #expect(focus == "#A1A1AA")
        #expect(contrast(outline, fill) >= 3, "outline on the fill: \(contrast(outline, fill)):1")
        #expect(contrast(focus, fill) >= 3, "focus ring on the fill: \(contrast(focus, fill)):1")
        #expect(contrast(hex(colors.text.bold, dark: true), fill) >= 4.5)
        #expect(hex(colors.border.regular, dark: true) == hex(colors.background.sheet, dark: true),
                "the outline this replaces was the sheet's own colour")
    }
    #endif
}

/// Which look an input has: the error one wins, a dark sheet gets its own (base-layer fill, bold outline), and anything
/// else keeps what it had.
@Suite struct SheetFieldBorderTests {

    @Test func outsideASheet_theUsualLookStays_inBothAppearances() {
        for dark in [false, true] {
            #expect(SheetFieldBorder.choice(isError: false, isInSheet: false, isDark: dark) == .standard)
        }
    }

    @Test func onALightSheet_theUsualLookStays() {
        #expect(SheetFieldBorder.choice(isError: false, isInSheet: true, isDark: false) == .standard)
    }

    @Test func onADarkSheet_theSheetLookIsUsed() {
        #expect(SheetFieldBorder.choice(isError: false, isInSheet: true, isDark: true) == .onSheet)
    }

    @Test func aRejectedInput_keepsItsErrorLook_everywhere() {
        for sheet in [false, true] {
            for dark in [false, true] {
                #expect(SheetFieldBorder.choice(isError: true, isInSheet: sheet, isDark: dark) == .error)
            }
        }
    }

    /// Dark or light is the sheet's own colour: a dark theme on a device in light mode has a dark sheet.
    @Test func aSurfaceIsDark_byItsOwnLuminance() {
        #expect(SheetFieldBorder.isDark(luminance: 0))
        #expect(SheetFieldBorder.isDark(luminance: 0.05), "#3F3F46 is about 0.05")
        #expect(!SheetFieldBorder.isDark(luminance: 1))
        #expect(!SheetFieldBorder.isDark(luminance: 0.9), "#F4F4F5 is about 0.9")
        #expect(!SheetFieldBorder.isDark(luminance: 0.4))
    }
}
