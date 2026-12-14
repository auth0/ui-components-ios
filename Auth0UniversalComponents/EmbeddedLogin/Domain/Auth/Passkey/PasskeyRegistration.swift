import Foundation

/// The passkey the system sheet created for a new account: what the server stores. The sheet builds it and the Auth0
/// client sends it; nothing in between reads it.
///
/// It signs the user in from now on, so it is never logged, and printing it shows nothing of it.
struct PasskeyRegistration: Equatable, Sendable {
    let credentialID: Data
    let clientDataJSON: Data
    /// The authenticator's statement about the new key; the server refuses a passkey without one.
    let attestationObject: Data?
    let attachment: PasskeyAssertion.Attachment
}

extension PasskeyRegistration: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "PasskeyRegistration(<redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// What the system sheet answered when asked to create a passkey.
enum PasskeyRegistrationOutcome: Equatable, Sendable {
    /// The device created the passkey.
    case registration(PasskeyRegistration)
    /// The user closed the sheet. Not an error: nothing changes.
    case cancelled
    /// The sheet couldn't run: most often the app isn't associated with the passkey's domain (`ASAuthorizationError`
    /// 1004), or the device has no passcode.
    case failed
}
