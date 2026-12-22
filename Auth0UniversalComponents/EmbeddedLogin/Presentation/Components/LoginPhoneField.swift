import SwiftUI

/// The "Phone number" label, a country code button, the number field and the error under it. The country picker opens
/// as a sheet. Holds no rules: whoever hosts it decides what's wrong.
struct LoginPhoneField: View {
    @Binding var country: Country?
    @Binding var number: String
    let error: Auth0Text?
    /// Turned off while a request is on its way, so the country can't change under it.
    let isEnabled: Bool
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    /// Replaces the label over the field ("Phone number (Optional)"). `nil` keeps "Phone number".
    var label: Auth0Text?
    /// What VoiceOver reads for the field ("Phone number, optional"). `nil` keeps "Phone number".
    var accessibilityLabel: Auth0Text?
    /// A verified number: shown greyed and read-only, read by VoiceOver as one element ("Phone number,
    /// verified"), and not editable. There is no country button.
    var isLocked = false
    /// A request is on its way: taps and edits are ignored in the number, but it keeps its focus.
    var ignoresInput = false

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @State private var isPickerVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(label ?? LoginChannel.phone.fieldLabel)
                .accessibilityHidden(accessibilityLabel != nil || isLocked)
            if isLocked { verifiedField } else { editableField }

            if let error {
                LoginInlineError(error)
                    .padding(.top, theme.spacing.xs)
            }
        }
        .sheet(isPresented: $isPickerVisible) {
            CountryPickerView(selectedCountry: $country, isPickerVisible: $isPickerVisible)
        }
    }

    private var editableField: some View {
        // Edits are dropped rather than the field disabled, which would take away its focus.
        let text = Binding(get: { number }, set: { if !ignoresInput { number = $0 } })
        return LoginInputField(isInvalid: error != nil) {
            // Side by side, one under the other once large text leaves the number too little room.
            fieldLayout {
                countryButton
                TextField("", text: text)
                    .multilineTextAlignment(.leading)
                    .phoneInput()
                    .focused(isFocused)
                    .onSubmit(onSubmit)
                    .allowsHitTesting(!ignoresInput)
                    .accessibilityLabel(strings(accessibilityLabel ?? LoginChannel.phone.fieldLabel))
                    .accessibilityValue(strings(LoginFieldErrors.accessibilityValue(text: number, error: error)))
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var verifiedField: some View {
        LoginInputField(isReadOnly: true) {
            fieldLayout {
                if let country { Text("\(country.flag) \(country.code)") }
                Text(number)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(strings(accessibilityLabel)
                                ?? strings(.login.a11y.verifiedField(LoginChannel.phone.fieldLabel)))
        .accessibilityValue([country?.code, number].compactMap { $0 }.joined(separator: " "))
    }

    /// The country code and number read left to right in every language, as phone numbers are written.
    private var fieldLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.xs))
            : AnyLayout(HStackLayout(spacing: theme.spacing.md))
    }

    private var countryButton: some View {
        Button { isPickerVisible = true } label: {
            HStack(spacing: theme.spacing.xs) {
                // The emoji flag stands in until the design's flag images are added.
                Text(country.map { "\($0.flag) \($0.code)" } ?? "+")
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(strings(.login.a11y.countryCode))
        .accessibilityValue(country.map { strings(.login.a11y.countryValue($0.name(in: locale), $0.code)) }
                                ?? strings(.login.a11y.noCountry))
        .accessibilityHint(strings(.login.a11y.countryHint))
    }
}
