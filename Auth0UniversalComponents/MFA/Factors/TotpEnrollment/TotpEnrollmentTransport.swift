import Foundation

/// What an authenticator app needs to be set up: the `otpauth://` link to show as a QR code, and its parts for typing
/// the key in by hand. The link and the secret are secrets, and the account name is usually the user's email address,
/// so `description` leaves every value out and nothing may log them.
struct TotpEnrollmentKey: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible,
                          CustomReflectable {
    /// The `otpauth://` link, for the QR code.
    let uri: String
    /// The shared secret for typing in by hand, or `nil` when the link carries none.
    let secret: String?
    let issuer: String?
    let accountName: String?

    var description: String { "TotpEnrollmentKey(<redacted>)" }
    var debugDescription: String { description }
    /// `dump` and `Mirror` show nothing either.
    var customMirror: Mirror { Mirror(self, children: []) }
}

/// The answer to the first code the new authenticator app showed.
enum TotpEnrollmentConfirmation: Equatable {
    /// Accepted. The transport has already staged the credentials.
    case verified
    /// The code was wrong; the user can type the app's next one.
    case rejected
    /// Accepted, and the server asks for something more before it signs the user in (a recovery code to save).
    case anotherFactor([MfaFactorOffer])
}

/// What setting up an authenticator app needs from a server: a key to show, then a check of the first code.
///
/// Whoever assembles the flow supplies an implementation (Embedded Login has one). Both calls throw `MfaError` for a
/// failure that is not one of the answers above. `isWanted` is asked again if the request has to wait for its turn;
/// when it says no, nothing is sent.
@MainActor
protocol TotpEnrollmentTransport {
    /// The key to show. The same key as before while the server still waits for its code, so closing the sheet and
    /// opening it again never asks for a second secret.
    func start(while isWanted: () -> Bool) async throws -> TotpEnrollmentKey
    func confirm(code: String, while isWanted: () -> Bool) async throws -> TotpEnrollmentConfirmation
}
