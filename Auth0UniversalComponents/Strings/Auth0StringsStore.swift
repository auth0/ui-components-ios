import Foundation

/// POC: reads string tables straight from a bundle's `<language>.lproj` folders and keeps what it read.
///
/// It does not use `Bundle.localizedString(forKey:)`: that picks the language itself and can't say "this word is not
/// in the table" without a sentinel. Reading the tables lets the SDK walk its own fall back order.
enum Auth0StringsStore {
    /// The SDK's table (the catalog is `Localizable.xcstrings`).
    static let sdkTable = "Localizable"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var current = Auth0Strings.default
    nonisolated(unsafe) private static var tables: [String: [String: Auth0StringEntry]] = [:]
    nonisolated(unsafe) private static var raw: [URL: [String: Auth0StringEntry]] = [:]

    static var shared: Auth0Strings {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    static func setShared(_ strings: Auth0Strings) {
        lock.lock(); defer { lock.unlock() }
        current = strings
    }

    /// Forgets what was read. For tests that write a table and change it.
    static func reset() {
        lock.lock(); defer { lock.unlock() }
        tables = [:]
        raw = [:]
    }

    // MARK: - Which language folder

    /// The folder (`fr`, `en`) of `bundle` that serves `language`, or `nil` when it has none. A forced language that
    /// the bundle lacks is `nil`, not English: the caller walks on to the next place.
    static func localization(in bundle: Bundle, language: String?) -> String? {
        let available = bundle.localizations.filter { $0 != "Base" }
        let wanted = language.map { [$0] } ?? Locale.preferredLanguages
        for candidate in wanted {
            let normal = candidate.replacingOccurrences(of: "_", with: "-").lowercased()
            if let exact = available.first(where: { $0.lowercased() == normal }) { return exact }
            let base = normal.split(separator: "-").first.map(String.init) ?? normal
            let sameBase = available.first { $0.lowercased().split(separator: "-").first.map(String.init) == base }
            if let sameBase { return sameBase }
        }
        return nil
    }

    // MARK: - Reading a table

    static func table(in bundle: Bundle, table: String, localization: String) -> [String: Auth0StringEntry] {
        let id = "\(bundle.bundleURL.path)|\(table)|\(localization)"
        lock.lock()
        if let cached = tables[id] { lock.unlock(); return cached }
        lock.unlock()
        var entries: [String: Auth0StringEntry] = [:]
        if let url = bundle.url(forResource: table, withExtension: "strings", subdirectory: nil,
                                localization: localization),
           let dictionary = NSDictionary(contentsOf: url) as? [String: String] {
            for (key, value) in dictionary { entries[key] = .text(value) }
        }
        if let url = bundle.url(forResource: table, withExtension: "stringsdict", subdirectory: nil,
                                localization: localization),
           let dictionary = NSDictionary(contentsOf: url) as? [String: Any] {
            for (key, value) in dictionary {
                guard let body = value as? [String: Any] else { continue }
                // `%#@name@` names the variable; the variable holds the forms.
                let forms = body.values.compactMap { $0 as? [String: Any] }.first
                let cases = forms?.compactMapValues { $0 as? String }.filter {
                    ["zero", "one", "two", "few", "many", "other"].contains($0.key)
                }
                if let cases, !cases.isEmpty { entries[key] = .plural(cases) }
            }
        }
        lock.lock(); tables[id] = entries; lock.unlock()
        return entries
    }

    /// The SDK's English read from the raw `Localizable.xcstrings`. Swift Package Manager copies the catalog into the
    /// bundle without compiling it, so there is no `en.lproj` to read there. Xcode never reaches this.
    static func rawCatalog(in bundle: Bundle) -> [String: Auth0StringEntry] {
        guard let url = bundle.url(forResource: sdkTable, withExtension: "xcstrings") else { return [:] }
        lock.lock()
        if let cached = raw[url] { lock.unlock(); return cached }
        lock.unlock()
        var entries: [String: Auth0StringEntry] = [:]
        if let data = try? Data(contentsOf: url),
           let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let strings = root["strings"] as? [String: Any] {
            for (key, value) in strings {
                guard let body = value as? [String: Any],
                      let localizations = body["localizations"] as? [String: Any],
                      let english = localizations["en"] as? [String: Any] else { continue }
                if let unit = (english["stringUnit"] as? [String: Any])?["value"] as? String {
                    entries[key] = .text(unit)
                } else if let forms = ((english["variations"] as? [String: Any])?["plural"]) as? [String: Any] {
                    entries[key] = .plural(forms.compactMapValues { ($0 as? [String: Any]).flatMap {
                        ($0["stringUnit"] as? [String: Any])?["value"] as? String
                    } })
                }
            }
        }
        lock.lock(); raw[url] = entries; lock.unlock()
        return entries
    }
}
