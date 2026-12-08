import Auth0

/// The password a connection collects at the end of a sign-up, from `NextAction.confirmSignup(password:)`: whether it
/// is required, and the rules the server sent as hints.
///
/// The server decides. A password that meets every rule can still be rejected (it can enforce rules it doesn't list,
/// such as "3 of the 4 character types"), so the checks here are never stricter than it: they only say when the
/// password is worth sending.
struct SignupPasswordRules: Equatable, Sendable {

    /// One line of "Your password must contain".
    enum Rule: Hashable, Sendable {
        case minLength(Int)
        case characters(SignupPasswordComplexity.CharacterType)
    }

    /// The fewest characters, in UTF-16 code units as the server counts them. 0 when the server sent none.
    let minLength: Int
    /// Character types the password must contain, all of them, in the server's order.
    let characterTypes: [SignupPasswordComplexity.CharacterType]
    /// `false` lets the account be created without a password.
    var isRequired: Bool

    init(minLength: Int = 0, characterTypes: [SignupPasswordComplexity.CharacterType] = [], isRequired: Bool) {
        self.minLength = max(0, minLength)
        self.characterTypes = characterTypes.reduce(into: []) { types, type in
            if !types.contains(type) { types.append(type) }
        }
        self.isRequired = isRequired
    }

    init(_ password: SignupPassword) {
        self.init(minLength: password.complexity.minLength, characterTypes: password.complexity.characterTypes,
                  isRequired: password.isRequired)
    }

    /// The rules listed under the field: the length first, when there is one, then the character types.
    var rules: [Rule] {
        (minLength > 0 ? [.minLength(minLength)] : []) + characterTypes.map(Rule.characters)
    }

    func isMet(_ rule: Rule, by password: String) -> Bool {
        switch rule {
        case let .minLength(length): return password.utf16.count >= length
        case let .characters(type): return Self.contains(type, in: password)
        }
    }

    /// Every rule is met. With no rules, any password that isn't empty: an empty one is no password at all.
    func isSatisfied(by password: String) -> Bool {
        !password.isEmpty && rules.allSatisfy { isMet($0, by: password) }
    }

    /// Broad on purpose: counting a character the server doesn't would only make this stricter than it.
    private static func contains(_ type: SignupPasswordComplexity.CharacterType, in password: String) -> Bool {
        switch type {
        case .lowercase: return password.contains { $0.isLowercase }
        case .uppercase: return password.contains { $0.isUppercase }
        case .number: return password.contains { $0.isNumber }
        // Auth0's password policy counts a space as a special character.
        case .special: return password.contains { !$0.isLetter && !$0.isNumber }
        }
    }
}
