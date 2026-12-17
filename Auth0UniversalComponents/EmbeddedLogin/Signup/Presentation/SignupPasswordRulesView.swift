import Auth0
import SwiftUI

/// "Your password must contain" and one line per rule the server sent, each ticked once the password meets it. Each
/// line is one element for VoiceOver: the rule, then "met" or "not met".
struct SignupPasswordRulesView: View {
    let rules: SignupPasswordRules
    let password: String

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text(strings("signup.password.rules.heading"))
                .auth0TextStyle(theme.typography.helper)
                .foregroundStyle(theme.colors.text.bold)
                .accessibilityAddTraits(.isHeader)
            ForEach(rules.rules, id: \.self) { rule in
                row(rule, isMet: rules.isMet(rule, by: password))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ rule: SignupPasswordRules.Rule, isMet: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.xs) {
            Image(systemName: isMet ? "checkmark.circle" : "circle")
                .foregroundStyle(isMet ? theme.colors.foreground.success : theme.colors.text.disabled)
                .accessibilityHidden(true)
            Text(rule.title(using: strings))
                .foregroundStyle(isMet ? theme.colors.text.bold : theme.colors.text.regular)
        }
        .auth0TextStyle(theme.typography.helper)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isMet ? strings("signup.password.rules.metA11y")
                                 : strings("signup.password.rules.notMetA11y"))
    }
}

extension SignupPasswordRules.Rule {
    /// How the rule reads under "Your password must contain".
    var title: String { title(using: .current) }

    /// The same, in the words `strings` gives (a view passes the ones from its environment).
    func title(using strings: Auth0Strings) -> String {
        switch self {
        case let .minLength(length): return strings.plural("signup.password.rules.minLength", count: length)
        case .characters(.lowercase): return strings("signup.password.rules.lowercase")
        case .characters(.uppercase): return strings("signup.password.rules.uppercase")
        case .characters(.number): return strings("signup.password.rules.number")
        case .characters(.special): return strings("signup.password.rules.special")
        }
    }
}

#Preview("Rules") {
    VStack(spacing: 24) {
        SignupPasswordRulesView(rules: SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number],
                                                           isRequired: true), password: "")
        SignupPasswordRulesView(rules: SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number],
                                                           isRequired: true), password: "sun")
        SignupPasswordRulesView(rules: SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number],
                                                           isRequired: true), password: "sunrise42")
    }
    .padding()
}
