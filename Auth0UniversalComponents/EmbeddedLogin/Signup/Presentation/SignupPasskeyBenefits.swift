import SwiftUI

/// One reason to create a passkey: an icon, a short title and a line under it.
struct SignupPasskeyBenefit: Identifiable, Equatable {
    /// The icon's name in the SDK's media assets; drawn in the text colour.
    let iconAssetName: String
    let title: Auth0Text
    let detail: Auth0Text

    var id: String { iconAssetName }

    /// How this device confirms it's the user, in the words of its platform.
    static var deviceUnlock: Auth0Text {
        #if os(visionOS)
        return .signup.passkey.deviceUnlock.vision
        #elseif os(macOS)
        return .signup.passkey.deviceUnlock.mac
        #else
        return .signup.passkey.deviceUnlock.other
        #endif
    }

    /// The design's three, adapted from Universal Login's "Passkey Creation".
    static var standard: [SignupPasskeyBenefit] {
        [
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_fingerprint",
                                 title: .signup.passkey.benefit.noPassword.title,
                                 detail: .signup.passkey.benefit.noPassword.detail(deviceUnlock)),
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_devices",
                                 title: .signup.passkey.benefit.devices.title,
                                 detail: .signup.passkey.benefit.devices.detail),
            SignupPasskeyBenefit(iconAssetName: "ic_passkey_shield",
                                 title: .signup.passkey.benefit.phishing.title,
                                 detail: .signup.passkey.benefit.phishing.detail)
        ]
    }
}

/// The reasons to create a passkey, one row each. VoiceOver reads each row as one element, title then line.
struct SignupPasskeyBenefits: View {
    let benefits: [SignupPasskeyBenefit]

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings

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
                        Text(strings(benefit.title))
                            .auth0TextStyle(theme.typography.label)
                            .foregroundStyle(theme.colors.text.bold)
                        Text(strings(benefit.detail))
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
