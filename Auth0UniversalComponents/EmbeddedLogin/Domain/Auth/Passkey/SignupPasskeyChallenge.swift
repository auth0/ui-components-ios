import Auth0
import Foundation

/// What the system passkey sheet needs to create a passkey at the end of a sign-up, as the server sent it. It holds no
/// Auth0 or AuthenticationServices type, so the sign-up logic and its tests don't need either.
///
/// It holds the single-use challenge and the new user's handle: it is never logged, and printing it shows only the
/// relying party.
struct SignupPasskeyChallenge: Equatable, Sendable {

    /// The domain the passkey belongs to. Used as sent: never derived from the SDK's domain.
    let relyingPartyID: String
    /// The server's single-use challenge, decoded.
    let challenge: Data
    /// The account the passkey is created for, as the server names it.
    let userID: Data
    /// What the sheet shows the passkey as, e.g. "sarah.doe@example.com".
    let userName: String
    let userDisplayName: String
    let userVerification: PasskeyChallenge.UserVerification

    /// The only key type Apple's platform authenticator creates: ES256.
    static let platformAlgorithm = -7

    init(relyingPartyID: String, challenge: Data, userID: Data, userName: String, userDisplayName: String = "",
         userVerification: PasskeyChallenge.UserVerification = .preferred) {
        self.relyingPartyID = relyingPartyID
        self.challenge = challenge
        self.userID = userID
        self.userName = userName
        self.userDisplayName = userDisplayName
        self.userVerification = userVerification
    }

    /// `nil` when the offer accepts no key this device can create: the button would fail on every tap.
    init?(_ offer: SignupPasskeyOffer) {
        let options = offer.options
        guard options.publicKeyCredentialParameters.contains(where: { $0.alg == Self.platformAlgorithm }) else {
            return nil
        }
        let verification: PasskeyChallenge.UserVerification
        switch options.userVerification {
        case .required?: verification = .required
        case .discouraged?: verification = .discouraged
        case .preferred?, nil: verification = .preferred
        }
        self.init(relyingPartyID: options.relyingPartyId, challenge: options.challengeData, userID: options.userId,
                  userName: options.userName, userDisplayName: options.userDisplayName,
                  userVerification: verification)
    }
}

extension SignupPasskeyChallenge: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var description: String { "SignupPasskeyChallenge(relyingPartyID: \(relyingPartyID), challenge: <redacted>)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: ["relyingPartyID": relyingPartyID]) }
}
