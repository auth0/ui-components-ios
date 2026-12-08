import Auth0

/// What the user can do something about after answering a passkey, on the first screen: try again, or sign in another
/// way. Anything else the server answers is a step to take next or an error.
enum PasskeyRejection {
    static func failure(for error: EmbeddedAuthError) -> AuthFailure? {
        switch error.reason {
        // The server couldn't verify it. Its answer carries a new offer, or none: the button follows.
        case .insufficientAuthorization(.invalidPasskey, _):
            return .passkeyFailed
        // The passkey lacked what the server needs (no user handle). Nothing was sent; the sign-in is kept.
        case .invalidInput:
            return .passkeyFailed
        // Whether the server got it is unknown, so it isn't sent again: the next tap gets a new challenge.
        case .network:
            return .passkeyConnectionLost
        default:
            return nil
        }
    }
}
