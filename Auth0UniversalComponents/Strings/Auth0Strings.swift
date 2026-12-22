import Foundation

/// Where the Embedded screens' words come from, and in which language.
///
/// The SDK ships English. Your app brings the other languages in a string table of its own (an `.xcstrings` catalog
/// with the SDK's keys) and tells the SDK where it is:
///
/// ```swift
/// EmbeddedLoginView { credentials in … }
///     .auth0Strings(Auth0Strings(bundle: .main, table: "UniversalComponents"))
/// ```
///
/// A word is looked up in this order, and the first one found wins:
///
/// 1. your table, in the language in use;
/// 2. the SDK's own table in that language (the SDK has none beyond English today);
/// 3. the SDK's English;
/// 4. the key itself, so a missing word shows up as something you can search for.
///
/// The language in use is the first of the user's languages your table has, as iOS picks it for your app. Pass
/// `language` to force one, for an in-app language setting: `"fr"`, or `"fr-CA"` (which uses `fr` when your table has
/// no `fr-CA`).
public struct Auth0Strings: @unchecked Sendable, Equatable {
    /// The app's bundle that holds its table, or `nil` for no table of its own.
    public var bundle: Bundle?
    /// The name of the app's string table (the `.xcstrings` or `.strings` file without its extension).
    public var table: String
    /// A language to force, such as `"fr"` or `"fr-CA"`, or `nil` to follow the user's.
    public var language: String?

    /// Creates the place the words come from.
    ///
    /// - Parameters:
    ///   - bundle: The app's bundle that holds its table, or `nil` for the SDK's English only.
    ///   - table: The name of the app's string table.
    ///   - language: A language to force, or `nil` to follow the user's.
    public init(bundle: Bundle? = nil, table: String = "UniversalComponents", language: String? = nil) {
        self.bundle = bundle
        self.table = table
        self.language = language
    }

    /// No table of the app's, the user's language: the SDK's English.
    public static let `default` = Auth0Strings()

    public static func == (lhs: Auth0Strings, rhs: Auth0Strings) -> Bool {
        lhs.bundle?.bundleURL == rhs.bundle?.bundleURL && lhs.table == rhs.table && lhs.language == rhs.language
    }

    /// Which way the language in use reads, for the screens' layout. Follows the forced language, or the system's.
    var layoutIsRightToLeft: Bool {
        let language = language ?? Locale.preferredLanguages.first ?? "en"
        return Locale.Language(identifier: language).characterDirection == .rightToLeft
    }

    // MARK: - Reading a word

    /// The text, in the language in use. A custom screen reads its words with it:
    ///
    /// ```swift
    /// @Environment(\.auth0Strings) private var strings
    /// …
    /// Text(strings(row.title))
    /// ```
    public func callAsFunction(_ text: Auth0Text) -> String {
        switch text.storage {
        case let .verbatim(verbatim):
            return verbatim
        case let .key(key, arguments):
            let count = arguments.lazy.compactMap { if case let .int(number) = $0.value { number } else { nil } }.first
            guard let found = format(for: key, count: count) else { return key }
            return Self.format(found.format, locale: found.locale, arguments: arguments.map { argument($0) })
        }
    }

    /// The text, or `nil` when there is none.
    @_disfavoredOverload
    public func callAsFunction(_ text: Auth0Text?) -> String? {
        text.map { self($0) }
    }

    private func argument(_ argument: Auth0Text.Argument) -> CVarArg {
        switch argument.value {
        case let .text(text): return self(text)
        case let .int(number): return number
        }
    }

    /// The format for `key` and the locale it is in, walking the order above. `count` picks the plural form where
    /// Foundation can't (the SDK's raw catalog under `swift test`).
    func format(for key: String, count: Int? = nil) -> (format: String, locale: Locale)? {
        var sources: [(Bundle, String)] = []
        if let bundle { sources.append((bundle, table)) }
        sources.append((ResourceBundle.default, Auth0StringTables.sdkTable))
        for (bundle, table) in sources {
            guard let localization = Auth0StringTables.localization(in: bundle, language: language),
                  let found = Auth0StringTables.string(for: key, table: table, in: bundle, localization: localization)
            else { continue }
            return (found, Locale(identifier: localization))
        }
        // The SDK's English: compiled by Xcode, or read from the raw catalog under `swift test`.
        if let english = Auth0StringTables.string(for: key, table: Auth0StringTables.sdkTable,
                                                  in: ResourceBundle.default,
                                                  localization: "en") {
            return (english, Locale(identifier: "en"))
        }
        if let english = Auth0StringTables.sdkEnglish(for: key, count: count) {
            return (english, Locale(identifier: "en"))
        }
        return nil
    }

    private static func format(_ format: String, locale: Locale, arguments: [CVarArg]) -> String {
        // A word with no placeholders is shown as written, `%%` included as `%`.
        guard !arguments.isEmpty else { return format.replacingOccurrences(of: "%%", with: "%") }
        // A plural word's format comes from its `.stringsdict`, and Foundation picks the form for the locale.
        return String(format: format, locale: locale, arguments: arguments)
    }
}
