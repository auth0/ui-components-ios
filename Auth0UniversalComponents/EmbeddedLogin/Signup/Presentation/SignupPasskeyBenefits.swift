import SwiftUI

/// One reason to create a passkey: an icon, a short title and a line under it.
struct SignupPasskeyBenefit: Identifiable, Equatable {
    /// The icon's name in the SDK's media assets; drawn in the text colour.
    let iconAssetName: String
    let title: String
    let detail: String

    var id: String { title }

    /// How this device confirms it's the user, in the words of its platform.
    static var deviceUnlock: String {
        #if os(visionOS)
        return Auth0Strings.current("signup.passkey.deviceUnlock.vision")
        #elseif os(macOS)
        return Auth0Strings.current("signup.passkey.deviceUnlock.mac")
        #else
        return Auth0Strings.current("signup.passkey.deviceUnlock.other")
        #endif
    }

    /// The design's three, adapted from Universal Login's "Passkey Creation".
    /// Read when the screen is built, in the language in use then.
    static var standard: [SignupPasskeyBenefit] {
        [
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_fingerprint",
                                 title: Auth0Strings.current("signup.passkey.benefit.noPassword.title"),
                                 detail: Auth0Strings.current("signup.passkey.benefit.noPassword.detail",
                                                              deviceUnlock)),
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_devices",
                                 title: Auth0Strings.current("signup.passkey.benefit.devices.title"),
                                 detail: Auth0Strings.current("signup.passkey.benefit.devices.detail")),
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_shield",
                                 title: Auth0Strings.current("signup.passkey.benefit.phishing.title"),
                                 detail: Auth0Strings.current("signup.passkey.benefit.phishing.detail"))
        ]
    }
}

/// The reasons to create a passkey, one row each. VoiceOver reads each row as one element, title then line.
struct SignupPasskeyBenefits: View {
    let benefits: [SignupPasskeyBenefit]

    @Environment(\.auth0Theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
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
                    VStack(alignment: .leading, spacing: theme.spacing.xxs) {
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
