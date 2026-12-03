import Auth0

/// Which identifiers a sign-up asks for, and which of them are required. Read once, from the server's first answer
/// (`NextAction.signup(identifiers:passwordRequirement:)`). Kinds this flow has no screens for are left out of both
/// lists: a required one is reported by `SignupOffer.requiresUnsupportedKind` instead.
struct SignupRoles: Equatable, Sendable {
    /// The kinds the account can't be created without, email before phone.
    let required: [SignupIdentifierKind]
    /// The kinds the account can be created without, email before phone. Never one that is also required.
    let optional: [SignupIdentifierKind]

    init(required: [SignupIdentifierKind], optional: [SignupIdentifierKind] = []) {
        self.required = Self.ordered(required)
        self.optional = Self.ordered(optional).filter { !required.contains($0) }
    }

    /// Reads the server's offer. A kind that appears twice counts once, as required when either entry requires it.
    init(_ identifiers: [SignupIdentifier]) {
        let supported = identifiers.compactMap { identifier in
            SignupIdentifierKind(identifier.type).map { (kind: $0, isRequired: identifier.isRequired) }
        }
        self.init(required: supported.filter(\.isRequired).map(\.kind),
                  optional: supported.filter { !$0.isRequired }.map(\.kind))
    }

    /// Every kind the sign-up asks for, required ones first.
    var all: [SignupIdentifierKind] { required + optional }

    /// The order the sign-up goes in: the kinds' own, so email comes before phone.
    private static func ordered(_ kinds: [SignupIdentifierKind]) -> [SignupIdentifierKind] {
        SignupIdentifierKind.allCases.filter(kinds.contains)
    }
}
