import AuthenticationServices

/// Builds the system's passkey request from the server's offer, using its values as sent. The platform provider also
/// offers a passkey from a nearby device (the QR code), so no other provider is needed.
enum PasskeyAssertionRequestBuilder {
    static func request(for challenge: PasskeyChallenge) -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
            relyingPartyIdentifier: challenge.relyingPartyID)
        let request = provider.createCredentialAssertionRequest(challenge: challenge.challenge)
        request.allowedCredentials = challenge.allowedCredentialIDs.map {
            ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
        }
        request.userVerificationPreference = preference(for: challenge.userVerification)
        return request
    }

    static func preference(for verification: PasskeyChallenge.UserVerification)
        -> ASAuthorizationPublicKeyCredentialUserVerificationPreference {
        switch verification {
        case .required: return .required
        case .preferred: return .preferred
        case .discouraged: return .discouraged
        }
    }
}

extension PasskeyAssertion {
    /// What the system sheet returned, as the sign-in sends it.
    init(_ credential: ASAuthorizationPlatformPublicKeyCredentialAssertion) {
        var attachment = Attachment.platform
        if #available(iOS 16.6, macOS 13.5, visionOS 1.0, *), credential.attachment == .crossPlatform {
            attachment = .crossPlatform
        }
        self.init(credentialID: credential.credentialID,
                  userID: credential.userID,
                  clientDataJSON: credential.rawClientDataJSON,
                  authenticatorData: credential.rawAuthenticatorData,
                  signature: credential.signature,
                  attachment: attachment)
    }
}
