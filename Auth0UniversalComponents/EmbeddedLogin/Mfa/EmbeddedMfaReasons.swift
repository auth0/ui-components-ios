import Auth0

extension EmbeddedAuthErrorReason.InsufficientAuthorization {
    /// Whether the answer says the code the user typed was wrong, the one answer a check of a code gives besides a
    /// plain continuation (`.none`, which is a right code and another factor to go). Every other sub-reason belongs to
    /// a push poll, a password, a passkey, a sign-up or an enrollment, so no code check ever gets it.
    ///
    /// This is the one place that lists them all. When Auth0.swift adds a sub-reason, the compiler warns here (the
    /// enum is another module's, so the switch also has a default), and the factors that check a code follow without
    /// being edited. A push poll answers a different set, and reads its own.
    var isWrongCode: Bool {
        switch self {
        case .invalidCode, .invalidIdentifierOrCode:
            return true
        case .none, .authorizationPending, .slowDown, .invalidIdentifierOrPassword, .passwordRequired,
             .passwordNotAccepted, .invalidPassword, .invalidPasskey, .passkeyRegistrationFailed, .invalidPhone,
             .tooManyRequests, .enrollmentExpired, .validationError, .customFieldsMaxSizeExceeded, .passwordLeaked:
            return false
        @unknown default:
            return false
        }
    }
}
