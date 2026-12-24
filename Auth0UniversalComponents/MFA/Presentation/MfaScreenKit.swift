import SwiftUI

// The visual building blocks MFA screens share with the rest of the SDK, under neutral names. This is the one file in
// the Core's presentation that names where they live, so moving them later touches nothing else.

typealias MfaHeader = FactorScreenHeader
typealias MfaStyle = FactorScreenStyle
typealias MfaStatusLayout<Action: View> = StatusLayout<Action>
typealias MfaTextButton = FactorTextButton
/// The resend button, filled by default; `look: .text` is the plain text under a code screen's Verify.
typealias MfaResendButton = CountdownResendButton
typealias MfaRowButtonStyle = FactorRowButtonStyle
typealias MfaSpinner = BrandSpinner
typealias MfaPrimaryButton = LoginPrimaryButton
/// The header of the code screens: a masked number's `*` drawn small and top-aligned.
typealias MfaCodeHeader = LoginScreenHeader
/// Label, digit boxes, error, Verify and actions, laid out exactly as on the sign-in's code screen.
typealias MfaCodeEntryForm<Actions: View> = CodeEntryForm<Actions>
/// A value as the server masked it, with each `*` drawn small and top-aligned.
typealias MfaMaskedText = MaskedText
/// A field's label, above it.
typealias MfaFieldLabel = LoginFieldLabel
/// The digit boxes alone, for a sheet that pins its own Continue.
typealias MfaCodeField = LoginCodeField
/// A full-width outlined button, under the primary one.
typealias MfaSecondaryButton = LoginSecondaryButton
/// A label, a field for a secret the user types (hidden, with an eye to show it) and its error.
typealias MfaSecretField = LoginSecretField
/// A label, a value shown rather than typed, and a button that copies it with a brief "Copied" bubble.
typealias MfaCopyField = LoginCopyField
/// A box and its label that toggle together.
typealias MfaCheckbox = LoginCheckbox
/// Red helper text under a field.
typealias MfaInlineError = LoginInlineError
/// A question and the choices under it, side by side, one selected.
typealias MfaChoiceGroup<Choice: Hashable> = LoginChoiceGroup<Choice>
/// A line of text with an "Edit" link inline at its end.
typealias MfaEditableLine = LoginEditableLine

/// A label, a country button, the number field and the error under it.
typealias MfaPhoneField = LoginPhoneField
typealias MfaCountry = Country
/// A form's own check, and the server's error that goes when the user edits.
typealias MfaFieldErrors = LoginFieldErrors

/// What a phone number entry needs from the shared phone form, without naming it.
enum MfaPhoneInput {
    /// A number sent before, in international format, split into its country and laid out; with none, the device's
    /// country and nothing typed.
    static func start(for number: String = "") -> (country: MfaCountry?, number: String) {
        LoginPhoneForm.startingEntry(for: number)
    }

    /// `typed` laid out in the country's mask.
    static func format(_ typed: String, for country: MfaCountry?) -> String {
        PhoneNumberFormatter.format(typed, mask: country?.format)
    }

    /// `number` laid out for a country just picked.
    static func reformatted(_ number: String, for country: MfaCountry?) -> String {
        LoginPhoneForm.reformatted(number, for: country)
    }

    /// The whole number in international format, or `nil` when it can't be one.
    static func e164(number: String, country: MfaCountry?) -> String? {
        guard let country else { return nil }
        return PhoneNumberValidator.e164(dialCode: country.code, number: number, mask: country.format)
    }
}

extension View {
    /// Padding and background for an MFA screen.
    func mfaScreenChrome(theme: Auth0Theme, horizontalPadding: CGFloat? = nil,
                         topPadding: CGFloat? = nil) -> some View {
        embeddedScreenChrome(theme: theme, horizontalPadding: horizontalPadding, topPadding: topPadding)
    }
}
