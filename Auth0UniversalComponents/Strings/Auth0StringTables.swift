import Foundation

/// Finds a word in a bundle's compiled string tables with Foundation's own lookup.
///
/// Foundation picks the language folder (`fr.lproj`) and reads the `.strings` and `.stringsdict` Xcode compiled from
/// a catalog, plurals included. What it doesn't do is say "this word isn't here" or let a forced language fall back
/// to English, so this asks with a sentinel and the caller walks on to the next table.
enum Auth0StringTables {
    /// The SDK's table (the catalog is `Resources/Localizable.xcstrings`).
    static let sdkTable = "Localizable"

    /// Returned by Foundation for a word the table lacks.
    private static let missing = "\u{1}auth0.missing\u{1}"

    // MARK: - Which language folder

    /// The folder (`fr`, `en`, `pt-BR`) of `bundle` that serves `language`, or the user's languages when it is `nil`.
    ///
    /// `nil` when a forced language has no folder of its own language: `fr-CA` is served by `fr`, but never by `en`,
    /// so the caller walks on to the SDK's English instead of reading the wrong language's table.
    static func localization(in bundle: Bundle, language: String?) -> String? {
        let available = bundle.localizations.filter { $0 != "Base" }
        guard !available.isEmpty else { return nil }
        guard let language else {
            return Bundle.preferredLocalizations(from: available).first
        }
        guard let best = Bundle.preferredLocalizations(from: available, forPreferences: [language]).first,
              Self.languageCode(best) == Self.languageCode(language) else { return nil }
        return best
    }

    private static func languageCode(_ identifier: String) -> String? {
        Locale(identifier: identifier).language.languageCode?.identifier
    }

    // MARK: - Reading a word

    /// The word for `key` in `table` of `bundle`, in `localization`, or `nil` when that table lacks it.
    static func string(for key: String, table: String, in bundle: Bundle, localization: String) -> String? {
        guard let folder = localizedBundle(bundle, localization: localization) else { return nil }
        let found = folder.localizedString(forKey: key, value: missing, table: table)
        // A catalog compiles its source language's column even for words it has no text for, as `key = key`.
        // That is "no word", not a word.
        guard found != missing, found != key else { return nil }
        return found
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var folders: [String: Bundle] = [:]

    /// The `<localization>.lproj` folder of `bundle` as a bundle of its own, so Foundation reads that language.
    private static func localizedBundle(_ bundle: Bundle, localization: String) -> Bundle? {
        let id = "\(bundle.bundleURL.path)|\(localization)"
        lock.lock()
        defer { lock.unlock() }
        if let folder = folders[id] { return folder }
        guard let path = bundle.path(forResource: localization, ofType: "lproj"), let folder = Bundle(path: path)
        else { return nil }
        folders[id] = folder
        return folder
    }

    // MARK: - The SDK's English under `swift test`

    nonisolated(unsafe) private static var rawEnglish: [String: [String: String]]?

    /// The SDK's English read from its raw catalog, for when there is no compiled table: `swift build` copies an
    /// `.xcstrings` into the bundle without compiling it. Xcode always compiles it, so an app never reaches this.
    /// `count` picks the plural form, by English's rule.
    static func sdkEnglish(for key: String, count: Int?) -> String? {
        guard let forms = rawCatalog()[key] else { return nil }
        if let text = forms["text"] { return text }
        return forms[count == 1 ? "one" : "other"] ?? forms["other"]
    }

    private static func rawCatalog() -> [String: [String: String]] {
        lock.lock()
        defer { lock.unlock() }
        if let rawEnglish { return rawEnglish }
        var entries: [String: [String: String]] = [:]
        if let url = ResourceBundle.default.url(forResource: sdkTable, withExtension: "xcstrings"),
           let data = try? Data(contentsOf: url),
           let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let strings = root["strings"] as? [String: Any] {
            for (key, value) in strings {
                guard let english = ((value as? [String: Any])?["localizations"] as? [String: Any])?["en"]
                        as? [String: Any] else { continue }
                if let text = (english["stringUnit"] as? [String: Any])?["value"] as? String {
                    entries[key] = ["text": text]
                } else if let plural = (english["variations"] as? [String: Any])?["plural"] as? [String: Any] {
                    entries[key] = plural.compactMapValues {
                        (($0 as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                    }
                }
            }
        }
        rawEnglish = entries
        return entries
    }
}
