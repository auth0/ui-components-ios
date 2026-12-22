import SwiftUI
import Auth0UniversalComponents

/// The language the embedded screens speak in this sample.
///
/// The SDK ships English only. The French, Spanish, German and Arabic words live in this app, in
/// `UniversalComponents.xcstrings`, and the SDK is
/// told where with `Auth0Strings`. Changing the choice changes the value passed to `.auth0Strings(_:)`, so the
/// screens switch while they are on screen, with no restart. German is here to check longer text; Arabic is
/// right-to-left, and the SDK lays the screens out that way when it is chosen.
enum LanguageOption: String, CaseIterable, Identifiable {
    case system
    case english
    case french
    case spanish
    case german
    case arabic

    var id: String { rawValue }

    /// The picker's labels are written in their own language on purpose, as language pickers are.
    var title: String {
        switch self {
        case .system: return "System"
        case .english: return "English"
        case .french: return "Français"
        case .spanish: return "Español"
        case .german: return "Deutsch"
        case .arabic: return "العربية"
        }
    }

    /// `nil` follows the system language.
    var code: String? {
        switch self {
        case .system: return nil
        case .english: return "en"
        case .french: return "fr"
        case .spanish: return "es"
        case .german: return "de"
        case .arabic: return "ar"
        }
    }

    /// The app's table is `UniversalComponents.xcstrings`; the SDK falls back to its own English for any word the
    /// table lacks, and for a language the table has no column for.
    var strings: Auth0Strings {
        Auth0Strings(bundle: .main, table: "UniversalComponents", language: code)
    }

    static let storageKey = "sample_language"
}

/// A small floating menu on top of the embedded login to switch the language while it is on screen.
struct LanguagePicker: View {
    @Binding var selection: LanguageOption
    @Environment(\.auth0Theme) private var theme

    var body: some View {
        Menu {
            Picker("Language", selection: $selection) {
                ForEach(LanguageOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
        } label: {
            Label(selection.title, systemImage: "globe")
                .auth0TextStyle(theme.typography.label)
                .padding(.horizontal, theme.spacing.sm)
                .padding(.vertical, theme.spacing.xs)
                .background(.thinMaterial, in: Capsule())
        }
        .accessibilityIdentifier("sample.languagePicker")
    }
}
