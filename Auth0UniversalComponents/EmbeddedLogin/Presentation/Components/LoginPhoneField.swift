import SwiftUI

/// The "Phone number" label, a country code button, the number field and the error under it. The country picker opens
/// as a sheet. Holds no rules: whoever hosts it decides what's wrong.
struct LoginPhoneField: View {
    @Binding var country: Country?
    @Binding var number: String
    let error: String?
    /// Turned off while a request is on its way, so the country can't change under it.
    let isEnabled: Bool
    let isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    /// Replaces the label over the field ("Phone number (Optional)"). `nil` keeps "Phone number".
    var label: String?
    /// What VoiceOver reads for the field ("Phone number, optional"). `nil` keeps "Phone number".
    var accessibilityLabel: String?
    /// A verified number: shown as plain text with a check mark and "Verified", read by VoiceOver as one element
    /// ("Phone number, verified"), and not editable. There is no country button.
    var isLocked = false
    /// A request is on its way: taps and edits are ignored in the number, but it keeps its focus.
    var ignoresInput = false
    /// The words of a button over the keyboard that does what Return does ("Next", "Continue"). The phone keypad has
    /// no Return key. `nil` adds no button. It shows only while this field has the focus, and only on iOS.
    var returnKeyTitle: String?

    @Environment(\.auth0Theme) private var theme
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
            HStack(spacing: theme.spacing.md) {
                countryButton
                TextField("", text: text)
                    .phoneInput()
                    .focused(isFocused)
                    .onSubmit(onSubmit)
                    .allowsHitTesting(!ignoresInput)
                    .accessibilityLabel(accessibilityLabel ?? LoginChannel.phone.fieldLabel)
                    .accessibilityValue(LoginFieldErrors.accessibilityValue(text: number, error: error))
                    .keyboardReturnButton(returnKeyTitle, isShown: isFocused.wrappedValue, action: onSubmit)
            }
        }
    }

    private var verifiedField: some View {
        LoginInputField {
            HStack(spacing: theme.spacing.md) {
                if let country { Text("\(country.flag) \(country.code)") }
                Text(number)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } trailing: {
            LoginVerifiedMark()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel ?? "\(LoginChannel.phone.fieldLabel), verified")
        .accessibilityValue([country?.code, number].compactMap { $0 }.joined(separator: " "))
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
        .accessibilityLabel("Country code")
        .accessibilityValue(country.map { "\($0.name), \($0.code)" } ?? "None selected")
        .accessibilityHint("Opens the list of countries")
    }
}
