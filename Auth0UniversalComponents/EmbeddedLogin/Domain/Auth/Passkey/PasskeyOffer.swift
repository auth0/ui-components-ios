import Auth0

/// The passkey the server offers to sign in with, while it can still be answered.
///
/// The server offers one in a menu where nobody is identified yet: the first one, or the one after a passkey it
/// couldn't verify. The offer lasts only until another step is submitted, and each challenge is good for one answer.
/// So every new menu replaces the offer (a menu without one ends it), and answering it spends it.
struct PasskeyOffer: Equatable {
    private(set) var challenge: PasskeyChallenge?

    /// The server's latest menu.
    mutating func update(from nextActions: [NextAction]) {
        challenge = PasskeyChallenge(offeredIn: nextActions)
    }

    /// The challenge, to answer now; it can't be answered again.
    mutating func spend() -> PasskeyChallenge? {
        defer { challenge = nil }
        return challenge
    }
}
