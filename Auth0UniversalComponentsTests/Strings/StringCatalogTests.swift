import Foundation
import Testing

/// The SDK's English catalog and the sample app's tables (French, Spanish, German, Arabic), read as JSON from the
/// source tree.
@Suite
struct StringCatalogTests {

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let sdk = root.appendingPathComponent("Auth0UniversalComponents")
    /// Where the embedded flows' words live. My Account screens are not converted.
    private static let embeddedFolders = ["EmbeddedLogin", "MFA", "Toast", "Core/Utils/CountryCodePicker"]

    private struct Entry {
        var comment: String?
        /// The text, or the text of each plural form.
        var forms: [String: String]
        var isPlural: Bool
    }

    private static func catalog(at url: URL, language: String) throws -> [String: Entry] {
        let data = try Data(contentsOf: url)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        var result: [String: Entry] = [:]
        for (key, value) in strings {
            let body = try #require(value as? [String: Any])
            let localization = (body["localizations"] as? [String: Any])?[language] as? [String: Any]
            guard let localization else { continue }
            if let unit = (localization["stringUnit"] as? [String: Any])?["value"] as? String {
                result[key] = Entry(comment: body["comment"] as? String, forms: ["other": unit], isPlural: false)
            } else if let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: Any] {
                var forms: [String: String] = [:]
                for (category, form) in plural {
                    forms[category] = ((form as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                }
                result[key] = Entry(comment: body["comment"] as? String, forms: forms, isPlural: true)
            }
        }
        return result
    }

    private static func english() throws -> [String: Entry] {
        try catalog(at: sdk.appendingPathComponent("Resources/Localizable.xcstrings"), language: "en")
    }

    /// `%@`, `%lld`, `%1$@`: the conversions of a format, in position order.
    private static func placeholders(_ text: String) -> [String] {
        let regex = try? NSRegularExpression(pattern: #"%(?:(\d+)\$)?(?:l{0,2})([@dDuUxXfFeEgGcCsSp])"#)
        let range = NSRange(text.startIndex..., in: text)
        var positional: [(Int, String)] = []
        for (offset, match) in (regex?.matches(in: text, range: range) ?? []).enumerated() {
            let position = Range(match.range(at: 1), in: text).flatMap { Int(text[$0]) } ?? (offset + 1)
            let type = Range(match.range(at: 2), in: text).map { String(text[$0]) } ?? "?"
            positional.append((position, type == "d" ? "d" : type))
        }
        return positional.sorted { $0.0 < $1.0 }.map { "\($0.0):\($0.1)" }
    }

    // MARK: - Keys in code

    /// The keys in the generated `Auth0Text+Keys.swift`. A key used in code that isn't there doesn't compile.
    private static func generatedKeys() throws -> Set<String> {
        let text = try String(contentsOf: sdk.appendingPathComponent("Strings/Auth0Text+Keys.swift"), encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"Auth0Text\(key: "([^"]+)""#)
        let range = NSRange(text.startIndex..., in: text)
        return Set(regex.matches(in: text, range: range).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        })
    }

    /// Every key a member chain in the embedded flows' code names: `.login.code.title`, `Auth0Text.mfa.errors.close`.
    /// A chain may go on past its key (`.title.description`), so the longest prefix that is a key counts.
    private static func keysUsedInCode(known: Set<String>) throws -> Set<String> {
        let pattern = #"(?:Auth0Text|(?<![\w)\]]))\.((?:login|signup|mfa|common)(?:\.[A-Za-z0-9`]+)+)"#
        let regex = try NSRegularExpression(pattern: pattern)
        var keys: Set<String> = []
        for folder in embeddedFolders {
            let base = sdk.appendingPathComponent(folder)
            let walker = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)
            let urls = (walker?.allObjects as? [URL]) ?? []
            for url in urls where url.pathExtension == "swift" {
                var text = try String(contentsOf: url, encoding: .utf8)
                text = text.replacingOccurrences(of: "//[^\\n]*", with: "", options: .regularExpression)
                let range = NSRange(text.startIndex..., in: text)
                for match in regex.matches(in: text, range: range) {
                    guard let found = Range(match.range(at: 1), in: text) else { continue }
                    var parts = text[found].replacingOccurrences(of: "`", with: "")
                        .split(separator: ".").map(String.init)
                    while !parts.isEmpty, !known.contains(parts.joined(separator: ".")) { parts.removeLast() }
                    if !parts.isEmpty { keys.insert(parts.joined(separator: ".")) }
                }
            }
        }
        return keys
    }

    @Test func theTypedKeysAreTheCatalogsKeys() throws {
        let generated = try Self.generatedKeys()
        let english = Set(try Self.english().keys)
        let difference = generated.symmetricDifference(english).sorted()
        #expect(generated == english, "run scripts/generate-string-keys.py: \(difference)")
    }

    @Test func everyEnglishKeyIsUsedInCode() throws {
        let english = Set(try Self.english().keys)
        let used = try Self.keysUsedInCode(known: english)
        #expect(used.count > 100, "the scan would pass vacuously if it found no keys")
        let unused = english.subtracting(used).sorted()
        #expect(unused.isEmpty, "catalog keys no code reads: \(unused)")
    }

    @Test func everyEnglishEntryHasATranslatorComment() throws {
        let bare = try Self.english().filter { ($0.value.comment ?? "").isEmpty }.keys.sorted()
        #expect(bare.isEmpty, "no comment for: \(bare)")
    }

    // MARK: - The sample app's tables

    /// The languages the sample app's table has, and the plural forms each needs (CLDR).
    private static let appLanguages: [String: Set<String>] = [
        "fr": ["one", "many", "other"],
        "es": ["one", "many", "other"],
        "de": ["one", "other"],
        "ar": ["zero", "one", "two", "few", "many", "other"],
    ]

    private static func app(_ language: String) throws -> [String: Entry] {
        let url = root.appendingPathComponent("AppUIComponents/UniversalComponents.xcstrings")
        return try catalog(at: url, language: language)
    }

    @Test(arguments: appLanguages.keys.sorted())
    func everyTranslatedKeyExistsInEnglishWithTheSamePlaceholdersAndForms(language: String) throws {
        let english = try Self.english()
        let translated = try Self.app(language)
        #expect(translated.count > 100)
        var problems: [String] = []
        for (key, entry) in translated {
            guard let source = english[key] else { problems.append("\(key): not in English"); continue }
            if entry.isPlural != source.isPlural { problems.append("\(key): plural in one language only"); continue }
            // Each language's forms use the same placeholders as English's `other`.
            let expected = Self.placeholders(source.forms["other"] ?? "")
            for (category, text) in entry.forms where Self.placeholders(text) != expected {
                problems.append("\(key) [\(category)]: placeholders \(Self.placeholders(text)) vs \(expected)")
            }
            if entry.isPlural, entry.forms["other"] == nil { problems.append("\(key): no `other` form") }
        }
        #expect(problems.isEmpty, "\(language): \(problems.sorted())")
    }

    @Test(arguments: appLanguages.keys.sorted())
    func everyEnglishKeyHasAWord(language: String) throws {
        let missing = Set(try Self.english().keys).subtracting(try Self.app(language).keys).sorted()
        #expect(missing.isEmpty, "no \(language) for: \(missing)")
    }

    @Test(arguments: appLanguages.keys.sorted())
    func pluralsHaveTheFormsTheLanguageNeeds(language: String) throws {
        let needed = Self.appLanguages[language] ?? []
        let short = try Self.app(language).filter { $0.value.isPlural && !needed.isSubset(of: $0.value.forms.keys) }
        #expect(short.isEmpty, "\(language) plural missing a form of \(needed.sorted()): \(short.keys.sorted())")
    }
}
