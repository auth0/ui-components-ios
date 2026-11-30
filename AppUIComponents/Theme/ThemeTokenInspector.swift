import Foundation
import SwiftUI
import Auth0UniversalComponents
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Lists every token of a theme with its value, colours in light and dark side by side, so you can see what
/// `theme.colors.text.regular` is without running a screen. Open one of the previews at the bottom, or show it with
/// your own theme: `ThemeTokenInspector(theme: myTheme)`. Tap a row to copy its key path.
struct ThemeTokenInspector: View {
    let theme: Auth0Theme

    @State private var query = ""
    @State private var copied: String?

    var body: some View {
        NavigationStack {
            List {
                if !colours.isEmpty {
                    Section("Colours") { ForEach(colours, id: \.path) { colourRow($0) } }
                }
                if !scalars.isEmpty {
                    Section("Spacing, radius and sizes") { ForEach(scalars, id: \.path) { scalarRow($0) } }
                }
                if !text.isEmpty {
                    Section("Typography") { ForEach(text, id: \.path) { textRow($0) } }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Theme tokens")
            .searchable(text: $query, prompt: "Filter, for example text.regular")
            .overlay(alignment: .bottom) { toast }
        }
    }

    // MARK: Rows

    private func colourRow(_ token: ColourToken) -> some View {
        Button { copy(token.path) } label: {
            HStack(spacing: 12) {
                swatch(token.colour, .light)
                swatch(token.colour, .dark)
                VStack(alignment: .leading, spacing: 2) {
                    Text(token.path).font(.system(.caption, design: .monospaced)).foregroundStyle(.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text("light \(Self.hex(token.colour, .light))   dark \(Self.hex(token.colour, .dark))")
                        .font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func scalarRow(_ token: ScalarToken) -> some View {
        Button { copy(token.path) } label: {
            HStack {
                Text(token.path).font(.system(.footnote, design: .monospaced))
                Spacer()
                Text(String(format: "%g", Double(token.value))).font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private func textRow(_ token: TextToken) -> some View {
        Button { copy(token.path) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(token.path).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary)
                Text("The quick brown fox").auth0TextStyle(token.style)
            }
        }
        .buttonStyle(.plain)
    }

    /// The colour as it renders in `scheme`, on a checkerboard-ish backing so transparency shows.
    private func swatch(_ colour: Color, _ scheme: ColorScheme) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color.gray.opacity(0.25))
            .overlay(RoundedRectangle(cornerRadius: 6).fill(colour))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.gray.opacity(0.5), lineWidth: 0.5))
            .frame(width: 34, height: 34)
            .environment(\.colorScheme, scheme)
    }

    @ViewBuilder
    private var toast: some View {
        if let copied {
            Text("Copied \(copied)")
                .font(.footnote)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(.thinMaterial, in: Capsule())
                .padding(.bottom, 12)
                .transition(.opacity)
        }
    }

    private func copy(_ path: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = path
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        #endif
        withAnimation { copied = path }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            withAnimation { if copied == path { copied = nil } }
        }
    }

    // MARK: Tokens

    private struct ColourToken { let path: String; let colour: Color }
    private struct ScalarToken { let path: String; let value: CGFloat }
    private struct TextToken { let path: String; let style: Auth0TextStyle }

    private var colours: [ColourToken] {
        let background = theme.colors.background, text = theme.colors.text, border = theme.colors.border
        return [
            ("colors.background.primary", background.primary),
            ("colors.background.primarySubtle", background.primarySubtle),
            ("colors.background.inverse", background.inverse),
            ("colors.background.accent", background.accent),
            ("colors.background.layerTop", background.layerTop),
            ("colors.background.layerMedium", background.layerMedium),
            ("colors.background.layerBase", background.layerBase),
            ("colors.background.error", background.error),
            ("colors.background.errorSubtle", background.errorSubtle),
            ("colors.background.success", background.success),
            ("colors.background.successSubtle", background.successSubtle),
            ("colors.text.bold", text.bold),
            ("colors.text.regular", text.regular),
            ("colors.text.disabled", text.disabled),
            ("colors.text.onPrimary", text.onPrimary),
            ("colors.text.onSuccess", text.onSuccess),
            ("colors.text.onError", text.onError),
            ("colors.border.bold", border.bold),
            ("colors.border.regular", border.regular),
            ("colors.border.subtle", border.subtle),
            ("colors.border.shadow", border.shadow)
        ]
        .map { ColourToken(path: "theme." + $0.0, colour: $0.1) }
        .filter(matches)
    }

    private var scalars: [ScalarToken] {
        let spacing = theme.spacing, radius = theme.radius, sizes = theme.sizes
        return [
            ("spacing.xxs", spacing.xxs), ("spacing.xs", spacing.xs), ("spacing.sm", spacing.sm),
            ("spacing.md", spacing.md), ("spacing.lg", spacing.lg), ("spacing.xl", spacing.xl),
            ("spacing.xxl", spacing.xxl), ("spacing.xxxl", spacing.xxxl),
            ("radius.small", radius.small), ("radius.medium", radius.medium),
            ("radius.inputField", radius.inputField), ("radius.button", radius.button),
            ("radius.large", radius.large), ("radius.pill", radius.pill),
            ("sizes.buttonHeight", sizes.buttonHeight), ("sizes.inputHeight", sizes.inputHeight),
            ("sizes.size2xlDimen", sizes.size2xlDimen), ("sizes.size3xlDimen", sizes.size3xlDimen),
            ("sizes.containerSizeLargeDimen", sizes.containerSizeLargeDimen),
            ("sizes.iconSmall", sizes.iconSmall), ("sizes.iconMedium", sizes.iconMedium),
            ("sizes.iconLarge", sizes.iconLarge)
        ]
        .map { ScalarToken(path: "theme." + $0.0, value: $0.1) }
        .filter(matches)
    }

    private var text: [TextToken] {
        let typography = theme.typography
        return [
            ("displayLarge", typography.displayLarge), ("displayMedium", typography.displayMedium),
            ("display", typography.display), ("titleLarge", typography.titleLarge),
            ("title", typography.title), ("body", typography.body), ("bodySmall", typography.bodySmall),
            ("label", typography.label), ("helper", typography.helper), ("overline", typography.overline)
        ]
        .map { TextToken(path: "theme.typography." + $0.0, style: $0.1) }
        .filter(matches)
    }

    private func matches(_ token: ColourToken) -> Bool { matches(path: token.path) }
    private func matches(_ token: ScalarToken) -> Bool { matches(path: token.path) }
    private func matches(_ token: TextToken) -> Bool { matches(path: token.path) }

    private func matches(path: String) -> Bool {
        query.isEmpty || path.localizedCaseInsensitiveContains(query)
    }

    // MARK: Hex

    /// `#RRGGBB`, with `@NN%` when it is not opaque, for `colour` as it renders in `scheme`.
    private static func hex(_ colour: Color, _ scheme: ColorScheme) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        #if canImport(UIKit)
        let style: UIUserInterfaceStyle = scheme == .dark ? .dark : .light
        UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #elseif canImport(AppKit)
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        appearance?.performAsCurrentDrawingAppearance {
            NSColor(colour).usingColorSpace(.sRGB)?.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        }
        #endif
        let base = String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()),
                          Int((blue * 255).rounded()))
        return alpha < 0.999 ? base + String(format: " @%d%%", Int((alpha * 100).rounded())) : base
    }
}

#Preview("Default theme") {
    ThemeTokenInspector(theme: Auth0Theme())
}

#Preview("Custom theme (Olive)") {
    ThemeTokenInspector(theme: ThemeOption.olive.theme)
}

#Preview("Custom theme (Purple)") {
    ThemeTokenInspector(theme: ThemeOption.purple.theme)
}
