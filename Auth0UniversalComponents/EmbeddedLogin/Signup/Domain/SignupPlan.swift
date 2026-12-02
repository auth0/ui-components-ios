/// What the sign-up does next.
enum SignupAction: Equatable {
    /// Send this identifier to the server. The user already typed it, so nothing is asked.
    case identify(SignupIdentifierValue)
    /// Create the account.
    case confirm
    /// Ask for this kind on its own entry screen (`SignupStep.collectIdentifier`).
    case ask(SignupIdentifierKind)
    /// The server offers nothing this flow can act on.
    case stuck
}

/// Decides what the sign-up does after the server's answer to `open` and after a verified code, so the app moves on
/// without a tap. The server's menu decides; this never fixes an order of its own. Pure: no requests.
enum SignupPlan {

    /// `held` are the values the user typed that haven't been sent yet, in sending order. The caller removes a value
    /// from it once it has been sent.
    ///
    /// Run it only after `open` and after a verified code. Never right after an identify: there the menu still lists
    /// the identify actions next to the code on its way, so the plan would send the held value too early, or confirm
    /// and abandon the code screen.
    ///
    /// - the menu offers to create the account and nothing is held: `confirm`;
    /// - the menu asks for the kind of a held value: `identify` the first such value;
    /// - the menu offers to create the account (every required identifier is verified, so what is still held is
    ///   optional and the menu has no use for it): `confirm`, so an optional identifier never blocks the user;
    /// - the menu asks for something else: `ask` for its first kind that isn't verified (the single-identifier
    ///   behaviour; a verified identifier is never asked for again, even if the menu still lists it);
    /// - otherwise: `stuck`.
    static func next(menu: SignupMenu, held: [SignupIdentifierValue],
                     verified: Set<SignupIdentifierKind> = []) -> SignupAction {
        if menu.canConfirm && held.isEmpty { return .confirm }
        if let value = held.first(where: { menu.askedFor.contains($0.kind) }) { return .identify(value) }
        if menu.canConfirm { return .confirm }
        if let kind = menu.askedFor.first(where: { !verified.contains($0) }) { return .ask(kind) }
        return .stuck
    }
}
