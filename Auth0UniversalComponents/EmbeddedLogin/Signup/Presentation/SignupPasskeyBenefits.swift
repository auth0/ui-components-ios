import SwiftUI

/// One reason to create a passkey: an icon, a short title and a line under it.
struct SignupPasskeyBenefit: Identifiable, Equatable {
    /// The icon's name in the SDK's media assets; drawn in the text colour.
    let iconAssetName: String
    let title: String
    let detail: String

    var id: String { title }

    /// The design's three, adapted from Universal Login's "Passkey Creation".
    static let standard: [SignupPasskeyBenefit] = [
        SignupPasskeyBenefit(iconAssetName: "ic_passkey_fingerprint", title: "No password to remember",
                             detail: "Use Face ID or your fingerprint to log in."),
        SignupPasskeyBenefit(iconAssetName: "ic_passkey_devices", title: "Works on your devices",
                             detail: "Your passkey syncs across devices that use the same account."),
        SignupPasskeyBenefit(iconAssetName: "ic_passkey_shield", title: "Resistant to phishing",
                             detail: "Passkeys protect you from fake sites.")
    ]
}

/// The reasons to create a passkey, one row each. VoiceOver reads each row as one element, title then line.
struct SignupPasskeyBenefits: View {
    let benefits: [SignupPasskeyBenefit]

    @Environment(\.auth0Theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md + theme.spacing.xxs) {
            ForEach(benefits) { benefit in
                HStack(alignment: .top, spacing: theme.spacing.md) {
                    Image(benefit.iconAssetName, bundle: ResourceBundle.default)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: theme.sizes.iconMedium, height: theme.sizes.iconMedium)
                        .frame(width: theme.sizes.iconLarge, height: theme.sizes.iconLarge)
                        .foregroundStyle(theme.colors.text.bold)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: theme.spacing.xxs / 2) {
                        Text(benefit.title)
                            .auth0TextStyle(theme.typography.label)
                            .foregroundStyle(theme.colors.text.bold)
                        Text(benefit.detail)
                            .auth0TextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.text.regular)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

#Preview {
    SignupPasskeyBenefits(benefits: SignupPasskeyBenefit.standard)
        .padding()
}
