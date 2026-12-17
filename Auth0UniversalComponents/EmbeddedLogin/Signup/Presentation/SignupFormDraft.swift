import Foundation

/// One field of the sign-up form: which identifier, and how it is asked for.
struct SignupFormField: Equatable {
    let kind: SignupIdentifierKind
    /// `true` marks the field required (`*`); `false` marks it "(Optional)" and lets the user leave it empty.
    let isRequired: Bool
    /// What the field starts with: the email as typed, or the phone in E.164 form.
    let initialValue: String
    /// A verified identifier: shown with its value, not editable, and never sent again.
    let isLocked: Bool
    /// The server's error for this field, shown under it until the user edits it.
    let errorMessage: String?

    init(kind: SignupIdentifierKind, isRequired: Bool, initialValue: String = "", isLocked: Bool = false,
         errorMessage: String? = nil) {
        self.kind = kind
        self.isRequired = isRequired
        self.initialValue = initialValue
        self.isLocked = isLocked
        self.errorMessage = errorMessage
    }

    /// The label over the field: "Email*" or "Phone number (Optional)". A locked field is neither.
    var label: String {
        let name = kind.channel.fieldLabel
        if isLocked { return name }
        return isRequired ? Auth0Strings.current("signup.form.field.required", name)
            : Auth0Strings.current("signup.form.field.optional", name)
    }

    /// What VoiceOver reads for the field: "Email, required", "Phone number, optional", "Email, verified".
    var accessibilityLabel: String {
        let name = kind.channel.fieldLabel
        if isLocked { return Auth0Strings.current("signup.form.field.verifiedA11y", name) }
        return isRequired ? Auth0Strings.current("signup.form.field.requiredA11y", name)
            : Auth0Strings.current("signup.form.field.optionalA11y", name)
    }
}

/// What the form's fields hold right now, and what that allows. Pure, so the rules are tested without a view.
struct SignupFormDraft {
    /// What one field holds, judged.
    enum Entry: Equatable {
        /// Nothing typed.
        case empty
        /// Typed, and a good value: an email trimmed, or a phone in E.164 form.
        case valid(String)
        /// Typed, and not an email or a number.
        case invalid
    }

    let fields: [SignupFormField]
    let email: String
    let number: String
    let country: Country?

    /// How the form judges `field`: a locked one holds its own value.
    func entry(for field: SignupFormField) -> Entry {
        if field.isLocked { return .valid(field.initialValue) }
        switch field.kind {
        case .email:
            let typed = email.trimmingCharacters(in: .whitespacesAndNewlines)
            if typed.isEmpty { return .empty }
            return EmailValidator.isValid(typed) ? .valid(typed) : .invalid
        case .phone:
            if number.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }
            guard let country, let e164 = PhoneNumberValidator.e164(dialCode: country.code, number: number,
                                                                    mask: country.format) else { return .invalid }
            return .valid(e164)
        }
    }

    /// Every required field is good and every optional one is either empty or good.
    var canContinue: Bool {
        fields.allSatisfy { field in
            switch entry(for: field) {
            case .valid: return true
            case .empty: return !field.isRequired
            case .invalid: return false
            }
        }
    }

    /// What Continue hands on, in the order of the fields: required and locked ones, and optional ones that are filled.
    var continueValues: [SignupIdentifierValue] {
        fields.compactMap { field in
            guard case let .valid(value) = entry(for: field) else { return nil }
            return SignupIdentifierValue(kind: field.kind, value: value)
        }
    }

    /// The message a format error shows under `field`, or `nil` when it holds nothing wrong.
    func validationMessage(for field: SignupFormField) -> String? {
        guard case .invalid = entry(for: field) else { return nil }
        switch field.kind {
        case .email: return SignupFailure.invalidEmail.message(for: .email)
        case .phone: return SignupFailure.invalidPhone.message(for: .phone)
        }
    }

    /// The first field the user still has to fill or fix, for the return key and focus: not a locked one, and not an
    /// empty optional one.
    var firstIncompleteField: SignupFormField? {
        fields.first { field in
            guard !field.isLocked else { return false }
            switch entry(for: field) {
            case .valid: return false
            case .empty: return field.isRequired
            case .invalid: return true
            }
        }
    }

    // MARK: Keyboard and focus

    /// What the return key of a field does.
    enum ReturnKey: Equatable {
        /// Moves on to the next field that can be edited.
        case next
        /// The last field: goes on with the form, like Continue.
        case `continue`
    }

    /// The field after `field` that can be edited (not a verified one), or `nil` when it is the last.
    func nextEditableField(after field: SignupFormField) -> SignupFormField? {
        guard let index = fields.firstIndex(where: { $0.kind == field.kind }) else { return nil }
        return fields[(index + 1)...].first { !$0.isLocked }
    }

    /// What the return key of `field` does: "Next" when an editable field follows, else it goes on with the form.
    func returnKey(for field: SignupFormField) -> ReturnKey {
        nextEditableField(after: field) == nil ? .continue : .next
    }

    /// Where the focus goes when the screen appears and when a request ends: the first field that shows an error
    /// (`errorKinds`), else the first one still to fill or fix, else the first one that can be edited, which is the
    /// one being changed when the form comes back from Edit. Never a verified field.
    func fieldToFocus(withErrorOn errorKinds: Set<SignupIdentifierKind> = []) -> SignupFormField? {
        fields.first { !$0.isLocked && errorKinds.contains($0.kind) }
            ?? firstIncompleteField
            ?? fields.first { !$0.isLocked }
    }

    // MARK: Words for VoiceOver

    /// What VoiceOver adds to Continue while it is off.
    static var continueDisabledHint: String { Auth0Strings.current("signup.form.continueDisabledHintA11y") }

    /// The messages in `new` that were not in `old`: the errors to read aloud, so one that is still there isn't read
    /// again when another appears.
    static func addedMessages(from old: [String], to new: [String]) -> [String] {
        new.filter { !old.contains($0) }
    }
}
