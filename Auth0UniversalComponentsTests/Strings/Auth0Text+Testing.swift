@testable import Auth0UniversalComponents
import Foundation

// Tests compare the SDK's words with the English they expect, read with the SDK's English (`Auth0Strings.default`).

extension Auth0Text {
    /// The text in the SDK's English.
    var english: String { Auth0Strings.default(self) }

    func contains(_ other: String) -> Bool { english.contains(other) }
    func hasPrefix(_ prefix: String) -> Bool { english.hasPrefix(prefix) }
    func hasSuffix(_ suffix: String) -> Bool { english.hasSuffix(suffix) }
    func localizedCaseInsensitiveContains(_ other: String) -> Bool { english.localizedCaseInsensitiveContains(other) }

    static func == (lhs: Auth0Text, rhs: String) -> Bool { lhs.english == rhs }
    static func != (lhs: Auth0Text, rhs: String) -> Bool { lhs.english != rhs }
}

func == (lhs: Auth0Text?, rhs: String?) -> Bool { lhs?.english == rhs }
func != (lhs: Auth0Text?, rhs: String?) -> Bool { lhs?.english != rhs }
