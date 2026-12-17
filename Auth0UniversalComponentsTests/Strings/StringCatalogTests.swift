import Foundation
import Testing

/// POC (option C): the English catalog and the sample app's French table, read as JSON from the source tree.
@Suite
struct StringCatalogTests {

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let sdk = root.appendingPathComponent("Auth0UniversalComponents")
    /// Where the embedded flows' words live. My Account screens are not converted.
    private static let embeddedFolders = ["EmbeddedLogin", "MFA"]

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

    private static func french() throws -> [String: Entry] {
        try catalog(at: root.appendingPathComponent("AppUIComponents/UniversalComponents.xcstrings"), language: "fr")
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

    /// Every complete literal in the embedded flows' code that looks like one of our keys.
    private static func keysUsedInCode() throws -> Set<String> {
        let regex = try NSRegularExpression(pattern: #""((?:login|signup|mfa|common)(?:\.[A-Za-z0-9]+)+)""#)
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
                    if let found = Range(match.range(at: 1), in: text) { keys.insert(String(text[found])) }
                }
            }
        }
        return keys
    }

    @Test func everyKeyUsedInCodeIsInTheEnglishCatalog() throws {
        let used = try Self.keysUsedInCode()
        let english = try Self.english()
        #expect(used.count > 100, "the scan would pass vacuously if it found no keys")
        let missing = used.filter { english[$0] == nil }.sorted()
        #expect(missing.isEmpty, "keys used in code but not in Localizable.xcstrings: \(missing)")
    }

    @Test func everyEnglishKeyIsUsedInCode() throws {
        let used = try Self.keysUsedInCode()
        let unused = try Self.english().keys.filter { !used.contains($0) }.sorted()
        #expect(unused.isEmpty, "catalog keys no code reads: \(unused)")
    }

    @Test func everyEnglishEntryHasATranslatorComment() throws {
        let bare = try Self.english().filter { ($0.value.comment ?? "").isEmpty }.keys.sorted()
        #expect(bare.isEmpty, "no comment for: \(bare)")
    }

    // MARK: - The French table

    @Test func everyFrenchKeyExistsInEnglishWithTheSamePlaceholdersAndForms() throws {
        let english = try Self.english()
        let french = try Self.french()
        #expect(french.count > 100)
        var problems: [String] = []
        for (key, translated) in french {
            guard let source = english[key] else { problems.append("\(key): not in English"); continue }
            if translated.isPlural != source.isPlural { problems.append("\(key): plural in one language only"); continue }
            // Each language's forms use the same placeholders as English's `other`.
            let expected = Self.placeholders(source.forms["other"] ?? "")
            for (category, text) in translated.forms where Self.placeholders(text) != expected {
                problems.append("\(key) [\(category)]: placeholders \(Self.placeholders(text)) vs \(expected)")
            }
            if translated.isPlural, translated.forms["other"] == nil { problems.append("\(key): no `other` form") }
        }
        #expect(problems.isEmpty, "\(problems.sorted())")
    }

    @Test func everyEnglishKeyHasAFrenchWord() throws {
        let missing = Set(try Self.english().keys).subtracting(try Self.french().keys).sorted()
        #expect(missing.isEmpty, "no French for: \(missing)")
    }

    @Test func pluralsFrenchNeedsAreAllThere() throws {
        // French uses `one`, `many` (millions) and `other`.
        let short = try Self.french().filter { $0.value.isPlural && $0.value.forms["many"] == nil }.keys.sorted()
        #expect(short.isEmpty, "French plural without `many`: \(short)")
    }
}
