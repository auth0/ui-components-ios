import Foundation

/// POC: a word of the MFA messages that is looked up when it is read, not when the messages are made, so a language
/// change after `MfaMessages()` was created still reaches it. An app that sets it keeps what it set.
///
/// ```swift
/// @Auth0Word("mfa.errors.close") public var close: String
/// ```
@propertyWrapper
public struct Auth0Word: Sendable {
    private let key: String
    private var override: String?

    /// - Parameter key: The word's key in the catalog.
    public init(_ key: String) { self.key = key }

    /// The app's own text if it set one, otherwise the word for the key in the language in use now.
    public var wrappedValue: String {
        get { override ?? Auth0Strings.current(key) }
        set { override = newValue }
    }
}
