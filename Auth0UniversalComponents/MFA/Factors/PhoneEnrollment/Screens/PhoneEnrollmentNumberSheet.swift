import SwiftUI

/// The bottom sheet that asks for the phone number the code goes to: the country and number, and Continue pinned at the
/// bottom. It is the content of a sheet the host presents over the list, so it draws no screen of its own.
struct PhoneEnrollmentNumberSheet: View {
    let model: PhoneEnrollmentModel
    let messages: MfaMessages

    @Environment(\.auth0Theme) private var theme
    @Environment(\.auth0Strings) private var strings
    @State private var country: MfaCountry?
    @State private var number: String
    @State private var errors = MfaFieldErrors()
    @FocusState private var isFocused: Bool

    init(model: PhoneEnrollmentModel, messages: MfaMessages = .default) {
        self.model = model
        self.messages = messages
        let start = MfaPhoneInput.start()
        _country = State(initialValue: start.country)
        _number = State(initialValue: start.number)
    }

    private var copy: PhoneEnrollmentMessages.NumberSheet { messages.phoneEnrollment.number }

    /// What the server or the connection said, in words.
    private var serverError: String? {
        switch model.problem {
        case .invalidNumber?: return copy.invalidNumber
        case .tooManyRequests?: return copy.tooManyRequests
        case nil: return model.requestError == .network ? copy.noConnection : nil
        }
    }

    var body: some View {
        // `messages` looks its words up as they are shown; reading the language re-draws them when it changes.
        let _ = strings
        Auth0BottomSheet(title: Text(copy.title), subtitle: Text(copy.subtitle), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            MfaPhoneField(country: $country, number: $number, error: errors.shown(server: serverError),
                          isEnabled: !model.isSending, isFocused: $isFocused, onSubmit: submit,
                          ignoresInput: model.isSending)
        }, footer: {
            MfaPrimaryButton(copy.send, isLoading: model.isSending,
                             isEnabled: !number.isEmpty && country != nil && errors.validation == nil, action: submit)
        })
        .onAppear { isFocused = true }
        .onChangeCompat(of: number) { typed in
            let formatted = MfaPhoneInput.format(typed, for: country)
            // Setting it comes back here once more, with nothing left to format.
            guard formatted == typed else { number = formatted; return }
            errors.userEdited()
        }
        .onChangeCompat(of: country?.flag) { _ in
            number = MfaPhoneInput.reformatted(number, for: country)
            errors.userEdited()
        }
        .onChangeCompat(of: serverError) { if $0 != nil { errors.serverReported() } }
        .announcing(errors.shown(server: serverError))
    }

    private func submit() {
        // Return on the keyboard bypasses the button's guards.
        guard !model.isSending, errors.validation == nil else { return }
        guard let e164 = MfaPhoneInput.e164(number: number, country: country) else {
            errors.validation = copy.invalidNumber
            return
        }
        model.submit(e164)
    }
}

#Preview("Number") {
    PhoneEnrollmentNumberSheet(model: PhoneEnrollmentModel())
}

#Preview("Number – sending") {
    PhoneEnrollmentNumberSheet(model: PhoneEnrollmentModel(isSending: true))
}

#Preview("Number – refused") {
    PhoneEnrollmentNumberSheet(model: PhoneEnrollmentModel(problem: .invalidNumber))
}
