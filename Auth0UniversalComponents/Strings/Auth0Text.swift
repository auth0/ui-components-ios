import Foundation

/// A piece of text on an Embedded screen: one of the SDK's words, looked up in the language in use when the screen
/// draws, or your own text, shown as you wrote it.
///
/// You write your own text the way you write a `String`:
///
/// ```swift
/// let messages = MfaMessages.default.with {
///     $0.authenticatorList.headers.challengeAdditional.title = "One more step"
///     $0.pushChallenge.description = { device in "Approve the request on \(device)." }
/// }
/// ```
///
/// A `String` held in a variable becomes one with ``init(_:)``. Your own text is never translated: give the words of
/// the language you show, or put them in your string table instead (see ``Auth0Strings``).
public struct Auth0Text: Hashable, Sendable {
    enum Storage: Hashable, Sendable {
        /// The app's own text, as written.
        case verbatim(String)
        /// One of the SDK's words, with what goes in its placeholders.
        case key(String, [Argument])
    }

    /// What goes into a placeholder: text (`%@`) or a whole number (`%lld`).
    public struct Argument: Hashable, Sendable {
        // swiftlint:disable:next nesting
        enum Value: Hashable, Sendable {
            case text(Auth0Text)
            case int(Int)
        }

        let value: Value

        init(_ text: some Auth0TextConvertible) { value = .text(text.auth0Text) }
        init(_ number: Int) { value = .int(number) }
    }

    let storage: Storage

    /// Your own text, shown as written, in every language.
    public init(_ text: String) { storage = .verbatim(text) }

    /// One of the SDK's words. Only the generated keys (`Auth0Text+Keys.swift`) make these.
    init(key: String, _ arguments: [Argument] = []) { storage = .key(key, arguments) }

    /// The catalog key, or `nil` for the app's own text. For tests and diagnostics.
    var key: String? {
        if case let .key(key, _) = storage { return key }
        return nil
    }

    /// The app's own text, or `nil` for one of the SDK's words.
    var verbatim: String? {
        if case let .verbatim(text) = storage { return text }
        return nil
    }

    /// True when it shows nothing: the app's own empty text.
    var isEmpty: Bool { verbatim?.isEmpty ?? false }
}

extension Auth0Text: ExpressibleByStringInterpolation {
    public init(stringLiteral value: String) { self.init(value) }

    public init(stringInterpolation: DefaultStringInterpolation) {
        self.init(stringInterpolation.description)
    }
}

extension Auth0Text: CustomStringConvertible {
    /// The text in the system language, with the SDK's own words. A screen reads it in its own language instead.
    public var description: String { Auth0Strings.default(self) }
}

/// What can go into a `%@` placeholder of one of the SDK's words: your text, or another of its words.
public protocol Auth0TextConvertible: Sendable {
    /// The value as text.
    var auth0Text: Auth0Text { get }
}

extension String: Auth0TextConvertible {
    public var auth0Text: Auth0Text { Auth0Text(self) }
}

extension Substring: Auth0TextConvertible {
    public var auth0Text: Auth0Text { Auth0Text(String(self)) }
}

extension Auth0Text: Auth0TextConvertible {
    public var auth0Text: Auth0Text { self }
}

/// An error whose words are one of the SDK's, or text it carries, for a screen to show in the language in use.
protocol Auth0TextError: LocalizedError {
    /// What the user is told; `nil` when the error carries nothing to show, and the screen says something general.
    var text: Auth0Text? { get }
}

extension Auth0TextError {
    /// In the system language, for a log or an app that only has the `Error`. A screen shows ``text`` instead.
    var errorDescription: String? { text?.description }
}

extension Auth0Text {
    /// What a screen shows for `error`: its words when it has them, its description when it is some other error that
    /// describes itself, else `nil`.
    static func of(_ error: Error) -> Auth0Text? {
        if let error = error as? Auth0TextError { return error.text }
        return (error as? LocalizedError)?.errorDescription.map { Auth0Text($0) }
    }
}
