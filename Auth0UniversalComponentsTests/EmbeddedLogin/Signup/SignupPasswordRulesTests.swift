import Auth0
import Testing
@testable import Auth0UniversalComponents

/// The rules a sign-up's password is checked against as the user types. Never stricter than the server.
@Suite struct SignupPasswordRulesTests {

    private let rules = SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number], isRequired: true)

    @Test func readsTheServersPassword() {
        let password = SignupPassword(isRequired: false,
                                      complexity: SignupPasswordComplexity(minLength: 10, characterTypes: [.special]))
        let read = SignupPasswordRules(password)
        #expect(read.minLength == 10)
        #expect(read.characterTypes == [.special])
        #expect(!read.isRequired)
    }

    @Test func listsTheLengthFirst_thenTheTypesInTheServersOrder() {
        let rules = SignupPasswordRules(minLength: 8, characterTypes: [.number, .lowercase, .special], isRequired: true)
        #expect(rules.rules == [.minLength(8), .characters(.number), .characters(.lowercase), .characters(.special)])
    }

    @Test func aTypeListedTwice_isOneRule() {
        let rules = SignupPasswordRules(characterTypes: [.number, .number], isRequired: true)
        #expect(rules.rules == [.characters(.number)])
    }

    @Test func noLength_isNoLengthRule() {
        #expect(SignupPasswordRules(minLength: 0, characterTypes: [.number], isRequired: true).rules
                == [.characters(.number)])
        #expect(SignupPasswordRules(minLength: -3, isRequired: true).rules.isEmpty)
    }

    @Test func theLength_isCountedInUTF16Units_asTheServerCounts() {
        let rules = SignupPasswordRules(minLength: 8, isRequired: true)
        #expect(!rules.isMet(.minLength(8), by: "abcdefg"))
        #expect(rules.isMet(.minLength(8), by: "abcdefgh"))
        // Each emoji is two UTF-16 units, so four of them are eight, though they are four characters.
        #expect(rules.isMet(.minLength(8), by: "😀😀😀😀"))
    }

    @Test(arguments: [
        (SignupPasswordComplexity.CharacterType.lowercase, "ABCé", true),
        (.lowercase, "ABC1", false),
        (.uppercase, "abcÉ", true),
        (.uppercase, "abc1", false),
        (.number, "abc٣", true),
        (.number, "abcd", false),
        (.special, "abc!", true),
        (.special, "abc€", true),
        (.special, "abc d", true),
        (.special, "abc1", false)
    ])
    func eachType_isBroad_soItIsNeverStricterThanTheServer(type: SignupPasswordComplexity.CharacterType,
                                                           password: String, isMet: Bool) {
        let rules = SignupPasswordRules(characterTypes: [type], isRequired: true)
        #expect(rules.isMet(.characters(type), by: password) == isMet)
    }

    @Test func isSatisfied_onlyWhenEveryRuleIsMet() {
        #expect(!rules.isSatisfied(by: ""))
        #expect(!rules.isSatisfied(by: "sunrise"))
        #expect(!rules.isSatisfied(by: "sunrises"))
        #expect(!rules.isSatisfied(by: "12345678"))
        #expect(rules.isSatisfied(by: "sunrise42"))
    }

    @Test func withNoRules_anyPasswordThatIsntEmpty_isSatisfied() {
        let rules = SignupPasswordRules(isRequired: true)
        #expect(!rules.isSatisfied(by: ""))
        #expect(rules.isSatisfied(by: "a"))
    }

    @Test func spacesAreKept_andCount() {
        let rules = SignupPasswordRules(minLength: 4, isRequired: true)
        #expect(rules.isSatisfied(by: "  ab"))
    }

    @Test func eachRule_readsAsTheDesignSays() {
        #expect(SignupPasswordRules.Rule.minLength(8).title(using: .default) == "At least 8 characters")
        #expect(SignupPasswordRules.Rule.minLength(1).title(using: .default) == "At least 1 character")
        #expect(SignupPasswordRules.Rule.characters(.lowercase).title(using: .default) == "A lowercase letter")
        #expect(SignupPasswordRules.Rule.characters(.uppercase).title(using: .default) == "An uppercase letter")
        #expect(SignupPasswordRules.Rule.characters(.number).title(using: .default) == "A number")
        #expect(SignupPasswordRules.Rule.characters(.special).title(using: .default) == "A special character")
    }
}
