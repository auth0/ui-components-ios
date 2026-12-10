import AuthenticationServices

/// Builds the system's request to create a passkey from the server's sign-up offer, using its values as sent. The
/// platform provider also lets the user save it on a nearby device (the QR code), so no other provider is needed.
enum PasskeyRegistrationRequestBuilder {
    static func request(for challenge: SignupPasskeyChallenge)
        -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(
            relyingPartyIdentifier: challenge.relyingPartyID)
        let request = provider.createCredentialRegistrationRequest(challenge: challenge.challenge,
                                                                   name: challenge.userName,
                                                                   userID: challenge.userID)
        if !challenge.userDisplayName.isEmpty { request.displayName = challenge.userDisplayName }
        request.userVerificationPreference = PasskeyAssertionRequestBuilder.preference(for: challenge.userVerification)
        return request
    }
}

/// What the system sheet returns for a created passkey, as the sign-up reads it. The system's registration is one;
/// tests use their own, since the system's types can't be created outside AuthenticationServices.
protocol SystemPasskeyRegistrationCredential {
    var credentialID: Data { get }
    var rawClientDataJSON: Data { get }
    var rawAttestationObject: Data? { get }
    /// Saved on another device (a phone's QR code, a security key) rather than this one or its iCloud Keychain.
    var isCrossPlatform: Bool { get }
}

extension ASAuthorizationPlatformPublicKeyCredentialRegistration: SystemPasskeyRegistrationCredential {
    var isCrossPlatform: Bool {
        guard #available(iOS 16.6, macOS 13.5, visionOS 1.0, *) else { return false }
        return attachment == .crossPlatform
    }
}

extension PasskeyRegistration {
    /// What the system sheet returned, as the sign-up sends it.
    init(_ credential: SystemPasskeyRegistrationCredential) {
        self.init(credentialID: credential.credentialID,
                  clientDataJSON: credential.rawClientDataJSON,
                  attestationObject: credential.rawAttestationObject,
                  attachment: credential.isCrossPlatform ? .crossPlatform : .platform)
    }
}

extension PasskeyRegistrationOutcome {
    /// What the sheet's credential means for the sign-up: a passkey, or something this flow didn't ask for.
    static func reading(_ credential: Any) -> PasskeyRegistrationOutcome {
        guard let passkey = credential as? SystemPasskeyRegistrationCredential else { return .failed }
        return .registration(PasskeyRegistration(passkey))
    }
}
