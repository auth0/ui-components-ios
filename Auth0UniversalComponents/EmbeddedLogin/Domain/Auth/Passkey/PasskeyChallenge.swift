import Auth0
import Foundation

/// What the system passkey sheet needs to ask the user for a passkey, as the server sent it. It holds no Auth0 or
/// AuthenticationServices type, so the sign-in logic and its tests don't need either.
///
/// It holds the single-use challenge: it is never logged, and printing it shows only the relying party.
struct PasskeyChallenge: Equatable, Sendable {

    /// Whether the device must check it's the user (Face ID, Touch ID, the passcode) before using the passkey.
    enum UserVerification: Equatable, Sendable {
        case required
        case preferred
        case discouraged
    }

    /// The domain the passkey belongs to. Used as sent: never derived from the SDK's domain.
    let relyingPartyID: String
    /// The server's single-use challenge, decoded.
    let challenge: Data
    /// The passkeys the server accepts; empty means any passkey for `relyingPartyID`.
    let allowedCredentialIDs: [Data]
    let userVerification: UserVerification
}

extension PasskeyChallenge {
    /// The passkey the server offers in `nextActions`, if it offers one.
    init?(offeredIn nextActions: [NextAction]) {
        for case let .verifyPasskey(options, _) in nextActions {
            self.init(options)
            return
        }
        return nil
    }

    init(_ options: PasskeyRequestOptions) {
        relyingPartyID = options.relyingPartyId
        challenge = options.challengeData
        allowedCredentialIDs = options.allowedCredentialIds
        switch options.userVerification {
        case .required: userVerification = .required
        case .preferred: userVerification = .preferred
        case .discouraged: userVerification = .discouraged
        }
    }
}

extension PasskeyChallenge: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "PasskeyChallenge(relyingPartyID: \(relyingPartyID), challenge: <redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: ["relyingPartyID": relyingPartyID]) }
}
