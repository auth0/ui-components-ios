import SwiftUI

/// The bottom sheet that asks for the phone number the code goes to: the country and number, and Continue pinned at the
/// bottom. It is the content of a sheet the host presents over the list, so it draws no screen of its own.
struct PhoneEnrollmentNumberSheet: View {
    let model: PhoneEnrollmentModel
    /// The words, read once: `MfaMessages` builds a factor's defaults on every read, so the body doesn't ask again.
    private let words: PhoneEnrollmentMessages

    @State private var country: MfaCountry?
    @State private var number: String
    @State private var errors = MfaFieldErrors()
    @FocusState private var isFocused: Bool

    init(model: PhoneEnrollmentModel, messages: MfaMessages = .default) {
        self.model = model
        words = messages.phoneEnrollment
        let start = MfaPhoneInput.start(for: model.number)
        _country = State(initialValue: start.country)
        _number = State(initialValue: start.number)
    }

    private var copy: PhoneEnrollmentMessages.NumberSheet { words.number }

    /// What the server or the connection said, in words.
    private var serverError: String? {
        switch model.problem {
        case .invalidNumber?: return copy.invalidNumber
        case .tooManyRequests?: return copy.tooManyRequests
        case nil: return model.requestError == .network ? copy.noConnection : nil
        }
    }

    var body: some View {
        Auth0BottomSheet(title: Text(copy.title),
                         subtitle: Text(words.numberSubtitle(for: model.ways)),
                         closeLabel: Text(copy.close),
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
        let decision = PhoneEnrollmentNumberSubmit.decide(
            isSending: model.isSending, hasValidationError: errors.validation != nil,
            e164: MfaPhoneInput.e164(number: number, country: country))
        switch decision {
        case .ignore: break
        case .refuse: errors.validation = copy.invalidNumber
        case let .send(e164): model.submit(e164)
        }
    }
}

/// What Return on the keyboard or Continue does with the number as typed. Return bypasses the button's guards, so they
/// live here, where they are tested. Pure.
enum PhoneEnrollmentNumberSubmit {
    enum Decision: Equatable {
        /// Nothing: a request is running, or the number already shows an error the user hasn't edited away.
        case ignore
        /// The number can't be one: show the error, send nothing.
        case refuse
        /// Send this number, in international format.
        case send(String)
    }

    /// `e164` is the number as typed in international format, or `nil` when it can't be one.
    static func decide(isSending: Bool, hasValidationError: Bool, e164: @autoclosure () -> String?) -> Decision {
        guard !isSending, !hasValidationError else { return .ignore }
        guard let number = e164() else { return .refuse }
        return .send(number)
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

#Preview("Number – text or call, coming back") {
    PhoneEnrollmentNumberSheet(model: PhoneEnrollmentModel(number: "+14155550123", ways: [.text, .voice]))
}
