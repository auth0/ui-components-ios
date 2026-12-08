import Foundation

/// The passkey the user picked in the system sheet, signed over the server's challenge: what the server checks. The
/// sheet builds it and the Auth0 client sends it; nothing in between reads it.
///
/// It signs the user in, so it is never logged, and printing it shows nothing of it.
struct PasskeyAssertion: Equatable, Sendable {

    /// Where the passkey came from.
    enum Attachment: Equatable, Sendable {
        /// This device, or the user's iCloud Keychain.
        case platform
        /// Another device, such as a phone scanned with the camera, or a security key.
        case crossPlatform
    }

    let credentialID: Data
    /// The account the passkey belongs to; the server can't sign anyone in without it.
    let userID: Data?
    let clientDataJSON: Data
    let authenticatorData: Data?
    let signature: Data?
    let attachment: Attachment
}

extension PasskeyAssertion: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "PasskeyAssertion(<redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}
