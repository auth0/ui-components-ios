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

/// What the system sheet returns for a passkey, as the sign-in reads it. The system's assertion is one; tests use their
/// own, since the system's types can't be created outside AuthenticationServices.
protocol SystemPasskeyCredential {
    var credentialID: Data { get }
    var userID: Data! { get }
    var rawClientDataJSON: Data { get }
    var rawAuthenticatorData: Data! { get }
    var signature: Data! { get }
    /// From another device (a phone's QR code, a security key) rather than this one or its iCloud Keychain.
    var isCrossPlatform: Bool { get }
}

extension ASAuthorizationPlatformPublicKeyCredentialAssertion: SystemPasskeyCredential {
    var isCrossPlatform: Bool {
        guard #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) else { return false }
        return attachment == .crossPlatform
    }
}

extension PasskeyAssertion {
    /// What the system sheet returned, as the sign-in sends it.
    init(_ credential: SystemPasskeyCredential) {
        self.init(credentialID: credential.credentialID,
                  userID: credential.userID,
                  clientDataJSON: credential.rawClientDataJSON,
                  authenticatorData: credential.rawAuthenticatorData,
                  signature: credential.signature,
                  attachment: credential.isCrossPlatform ? .crossPlatform : .platform)
    }
}

extension PasskeyOutcome {
    /// What the sheet's credential means for the sign-in: a passkey, or something this flow didn't ask for.
    static func reading(_ credential: Any) -> PasskeyOutcome {
        guard let passkey = credential as? SystemPasskeyCredential else { return .failed }
        return .assertion(PasskeyAssertion(passkey))
    }
}
