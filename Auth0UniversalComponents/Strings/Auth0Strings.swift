import Foundation

/// POC (internationalisation, option C): where the SDK's words come from.
///
/// The SDK ships English only, in its own `Localizable` catalog. The app brings its own words (French, say) in a
/// string table of its own and tells the SDK where it is. A key is looked up in this order, and the first hit wins:
///
/// 1. the app's table, in the chosen language (``bundle`` and ``table``);
/// 2. the SDK's own table in that language (the SDK has none beyond English today);
/// 3. the SDK's English;
/// 4. the key itself, so a missing word shows up as something you can search for.
///
/// The SDK does this fall back itself: a forced ``language`` does not fall back to English on its own.
///
/// ```swift
/// EmbeddedLoginView { credentials in … }
///     .auth0Strings(Auth0Strings(bundle: .main, table: "UniversalComponents", language: "fr"))
/// ```
///
/// Passing nothing is the same as today: the system language, with the SDK's English.
public struct Auth0Strings: @unchecked Sendable, Equatable {
    /// The app's bundle that holds its table, or `nil` for no table of its own.
    public var bundle: Bundle?
    /// The name of the app's string table (the `.xcstrings` or `.strings` file without its extension).
    public var table: String
    /// A language to force, such as `"fr"` or `"fr-CA"`, or `nil` to follow the system's.
    public var language: String?

    /// Creates the place the words come from.
    ///
    /// - Parameters:
    ///   - bundle: The app's bundle that holds its table, or `nil` for the SDK's English only.
    ///   - table: The name of the app's string table.
    ///   - language: A language to force, or `nil` to follow the system's.
    public init(bundle: Bundle? = nil, table: String = "UniversalComponents", language: String? = nil) {
        self.bundle = bundle
        self.table = table
        self.language = language
    }

    /// No table of the app's, the system language: the SDK as it is without this feature.
    public static let `default` = Auth0Strings()

    public static func == (lhs: Auth0Strings, rhs: Auth0Strings) -> Bool {
        lhs.bundle?.bundleURL == rhs.bundle?.bundleURL && lhs.table == rhs.table && lhs.language == rhs.language
    }

    // MARK: - Reading a word

    /// The word for `key`, with `arguments` put into its placeholders (`%@` for text, `%lld` for a whole number,
    /// `%1$@` when the order matters). A word with no arguments has its `%%` read as a `%`.
    public func callAsFunction(_ key: String, _ arguments: CVarArg...) -> String {
        guard let found = entry(for: key) else { return key }
        let format = found.entry.text(for: nil)
        return Self.format(format, arguments: arguments, localization: found.localization)
    }

    /// The word for `key` in the form that fits `count` (`one`, `other`, and `many` where the language has it),
    /// with `count` as the first argument and `arguments` after it.
    public func plural(_ key: String, count: Int, _ arguments: CVarArg...) -> String {
        guard let found = entry(for: key) else { return key }
        let format = found.entry.text(for: Auth0PluralRule.category(count, localization: found.localization))
        return Self.format(format, arguments: [count] + arguments, localization: found.localization)
    }

    /// `key` where it is found, or `nil`. Walks the order above.
    func entry(for key: String) -> (entry: Auth0StringEntry, localization: String)? {
        let sdk = ResourceBundle.default
        var sources: [(Bundle, String)] = []
        if let bundle { sources.append((bundle, table)) }
        sources.append((sdk, Auth0StringsStore.sdkTable))
        for (bundle, table) in sources {
            if let localization = Auth0StringsStore.localization(in: bundle, language: language),
               let entry = Auth0StringsStore.table(in: bundle, table: table, localization: localization)[key],
               // Xcode writes the source language's column of a catalog that has no words for it as `key = key`.
               // That is "no word", not a word.
               entry != .text(key) {
                return (entry, localization)
            }
        }
        // The SDK's English, compiled by Xcode, or read from the raw catalog under Swift Package Manager.
        if let entry = Auth0StringsStore.table(in: sdk, table: Auth0StringsStore.sdkTable, localization: "en")[key]
            ?? Auth0StringsStore.rawCatalog(in: sdk)[key] {
            return (entry, "en")
        }
        return nil
    }

    private static func format(_ text: String, arguments: [CVarArg], localization: String) -> String {
        guard !arguments.isEmpty else { return text.replacingOccurrences(of: "%%", with: "%") }
        return String(format: text, locale: Locale(identifier: localization), arguments: arguments)
    }

    // MARK: - The words outside a view

    /// What the words read outside a view (the MFA messages, the sign-in's errors) use. `.auth0Strings(_:)` keeps it
    /// equal to what the views see; a test can set it for its own task with `Auth0Strings.$override`.
    ///
    /// Public only because the default arguments of public initialisers read it: Swift does not allow an internal
    /// value there. A production version would keep it internal behind a different seam.
    public static var current: Auth0Strings { override ?? Auth0StringsStore.shared }

    /// Set for the length of one task, by tests. `nil` otherwise.
    @TaskLocal static var override: Auth0Strings?

    /// Called by `.auth0Strings(_:)`.
    static func setShared(_ strings: Auth0Strings) { Auth0StringsStore.setShared(strings) }
}

/// One word as the table holds it: a text, or the texts of its plural forms.
enum Auth0StringEntry: Equatable {
    case text(String)
    case plural([String: String])

    /// The text for `category` (`one`, `other`…), or the one text.
    func text(for category: String?) -> String {
        switch self {
        case let .text(text): return text
        case let .plural(cases): return cases[category ?? "other"] ?? cases["other"] ?? cases.values.first ?? ""
        }
    }
}

/// POC: the plural categories of the languages this was tried with. A production version should use Foundation's
/// (`String(localized:)` with an interpolation, which needs a key known at compile time) or the CLDR data.
enum Auth0PluralRule {
    static func category(_ count: Int, localization: String) -> String {
        let language = localization.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? "en"
        switch language {
        case "ja", "zh", "ko", "vi", "th", "id":
            return "other"
        case "fr", "pt":
            if count == 0 || count == 1 { return "one" }
            return count != 0 && count % 1_000_000 == 0 ? "many" : "other"
        case "es", "it":
            if count == 1 { return "one" }
            return count != 0 && count % 1_000_000 == 0 ? "many" : "other"
        default:
            return count == 1 ? "one" : "other"
        }
    }
}
