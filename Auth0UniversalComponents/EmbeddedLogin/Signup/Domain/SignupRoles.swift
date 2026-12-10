import Auth0

/// Which identifiers a sign-up asks for, and which of them are required. Read once, from the server's first answer
/// (`NextAction.signup(identifiers:passwordRequirement:)`). Kinds this flow has no screens for are left out of both
/// lists: a required one is reported by `SignupOffer.requiresUnsupportedKind` instead.
struct SignupRoles: Equatable, Sendable {
    /// The kinds the account can't be created without, email before phone.
    let required: [SignupIdentifierKind]
    /// The kinds the account can be created without, email before phone. Never one that is also required.
    let optional: [SignupIdentifierKind]
    /// Whether the connection also collects a password, at the end.
    let password: SignupCredentialRequirement
    /// Whether the connection offers a passkey at the end, as the account's one credential (never next to a password,
    /// and never in place of a required one). Announced on every platform; only the confirmation's offer says one can
    /// be created here.
    let passkey: SignupCredentialRequirement

    init(required: [SignupIdentifierKind], optional: [SignupIdentifierKind] = [],
         password: SignupCredentialRequirement = .none, passkey: SignupCredentialRequirement = .none) {
        self.required = Self.ordered(required)
        self.optional = Self.ordered(optional).filter { !required.contains($0) }
        self.password = password
        self.passkey = passkey
    }

    /// Reads the server's offer. A kind that appears twice counts once, as required when either entry requires it.
    init(_ identifiers: [SignupIdentifier], password: CredentialRequirement = .none,
         passkey: CredentialRequirement = .none) {
        let supported = identifiers.compactMap { identifier in
            SignupIdentifierKind(identifier.type).map { (kind: $0, isRequired: identifier.isRequired) }
        }
        self.init(required: supported.filter(\.isRequired).map(\.kind),
                  optional: supported.filter { !$0.isRequired }.map(\.kind),
                  password: SignupCredentialRequirement(password), passkey: SignupCredentialRequirement(passkey))
    }

    /// Every kind the sign-up asks for, required ones first.
    var all: [SignupIdentifierKind] { required + optional }

    /// The order the sign-up goes in: the kinds' own, so email comes before phone.
    private static func ordered(_ kinds: [SignupIdentifierKind]) -> [SignupIdentifierKind] {
        SignupIdentifierKind.allCases.filter(kinds.contains)
    }
}

/// Whether a sign-up collects a password (or offers a passkey), from the server's first answer. The password screen is
/// built from the confirmation's rules; this says whether it may be left out.
enum SignupCredentialRequirement: Equatable, Sendable {
    case none
    case optional
    case required

    init(_ requirement: CredentialRequirement) {
        switch requirement {
        case .none: self = .none
        case .optional: self = .optional
        case .required: self = .required
        }
    }
}
