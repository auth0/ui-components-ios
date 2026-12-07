import Auth0
import SwiftUI

/// "Your password must contain" and one line per rule the server sent, each ticked once the password meets it. Each
/// line is one element for VoiceOver: the rule, then "met" or "not met".
struct SignupPasswordRulesView: View {
    let rules: SignupPasswordRules
    let password: String

    @Environment(\.auth0Theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text("Your password must contain")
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
            Text(rule.title)
                .foregroundStyle(isMet ? theme.colors.text.bold : theme.colors.text.regular)
        }
        .auth0TextStyle(theme.typography.helper)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isMet ? "met" : "not met")
    }
}

extension SignupPasswordRules.Rule {
    /// How the rule reads under "Your password must contain".
    var title: String {
        switch self {
        case let .minLength(length): return length == 1 ? "At least 1 character" : "At least \(length) characters"
        case .characters(.lowercase): return "A lowercase letter"
        case .characters(.uppercase): return "An uppercase letter"
        case .characters(.number): return "A number"
        case .characters(.special): return "A special character"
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
