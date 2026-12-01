import SwiftUI

/// The sign-up form for two identifiers: an Email and a Phone field, each marked required (`*`) or "(Optional)", and
/// Continue under them. An optional field is skipped by leaving it empty.
///
/// The fields show in the order given; the coordinator puts required before optional, and email before phone.
///
/// Holds no flow: it renders the fields, checks their format with `SignupFormDraft`, and hands the values to
/// `onSubmit`. Continue is off until every required field is good and any optional one that is filled is good too,
/// and while a request runs. Return moves to the next field that can be edited; from the last one it goes on with the
/// form, and says what is wrong if Continue is off. The phone keypad has no Return key: there the user taps Continue.
/// A verified field is shown greyed and read-only. The focus goes to the field with an error, else the one to fill
/// or change, when the screen appears and when a request ends. While a request runs the fields ignore input but keep
/// the focus.
struct SignupFormScreen: View {
    let fields: [SignupFormField]
    let isLoading: Bool
    /// Receives the values to send, in the order of `fields`. From Continue: locked and required ones always,
    /// optional ones only when filled.
    let onSubmit: ([SignupIdentifierValue]) -> Void
    /// "Skip for now", under Continue, for a field the server turned down that the account can do without. `nil` has
    /// none: the form never offers it on its own.
    let onSkip: (() -> Void)?
    /// What VoiceOver adds after "Skip for now", naming what is left out.
    let skipHint: String?

    @Environment(\.auth0Theme) private var theme
    @Environment(\.embeddedEntry) private var entry
    @State private var email: String
    @State private var number: String
    @State private var country: Country?
    @State private var emailErrors = LoginFieldErrors()
    @State private var phoneErrors = LoginFieldErrors()
    /// The errors VoiceOver has read, so only a new one is read when another appears.
    @State private var announcedErrors: [String] = []
    @State private var announcement: String?
    /// Skip for now was the action tapped, so only it shows progress.
    @State private var isSkipping = false
    @FocusState private var isEmailFocused: Bool
    @FocusState private var isPhoneFocused: Bool

    init(fields: [SignupFormField], isLoading: Bool = false, onSkip: (() -> Void)? = nil, skipHint: String? = nil,
         onSubmit: @escaping ([SignupIdentifierValue]) -> Void) {
        self.fields = fields
        self.isLoading = isLoading
        self.onSkip = onSkip
        self.skipHint = skipHint
        self.onSubmit = onSubmit
        _email = State(initialValue: fields.first { $0.kind == .email }?.initialValue ?? "")
        // Set before the first render, so the form doesn't take it for an edit and hide a field's error.
        let phone = LoginPhoneForm.startingEntry(for: fields.first { $0.kind == .phone }?.initialValue ?? "")
        _country = State(initialValue: phone.country)
        _number = State(initialValue: phone.number)
    }

    private var draft: SignupFormDraft {
        SignupFormDraft(fields: fields, email: email, number: number, country: country)
    }

    var body: some View {
        let draft = self.draft
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: entry.messages.signUpTitle)

            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                ForEach(fields, id: \.kind) { field in
                    fieldView(field)
                        .submitLabel(draft.returnKey(for: field) == .next ? .next : .continue)
                }
            }

            // Off while a request runs, but not dimmed while it is showing progress.
            LoginPrimaryButton("Continue", isLoading: isLoading && !isSkipping,
                               isEnabled: draft.canContinue && !isLoading, action: submit)
                .accessibilityHint(draft.canContinue ? "" : SignupFormDraft.continueDisabledHint)
                .padding(.top, theme.spacing.xl)

            if let onSkip {
                LoginSkipButton(hint: skipHint, isLoading: isLoading && isSkipping, isEnabled: !isLoading) {
                    isSkipping = true
                    onSkip()
                }
                .padding(.top, theme.spacing.md)
            }
        }
        .announcing(announcement)
        .embeddedScreenChrome(theme: theme, scrolls: true)
        .onAppear {
            announcedErrors = shownErrors
            focusStart()
        }
        .onChangeCompat(of: email) { _ in
            emailErrors.userEdited()
        }
        .onChangeCompat(of: number) { typed in
            let formatted = PhoneNumberFormatter.format(typed, mask: country?.format)
            // Setting it comes back here once more, with nothing left to format.
            guard formatted == typed else { number = formatted; return }
            phoneErrors.userEdited()
        }
        // A new country brings its own mask, and can make a rejected number right.
        .onChangeCompat(of: country?.flag) { _ in
            number = LoginPhoneForm.reformatted(number, for: country)
            phoneErrors.userEdited()
        }
        .onChangeCompat(of: fields.map(\.errorMessage)) { _ in
            if field(.email)?.errorMessage != nil { emailErrors.serverReported() }
            if field(.phone)?.errorMessage != nil { phoneErrors.serverReported() }
            focusStart()
        }
        // Read what is new, not what was already there.
        .onChangeCompat(of: shownErrors) { shown in
            let added = SignupFormDraft.addedMessages(from: announcedErrors, to: shown)
            announcedErrors = shown
            announcement = added.isEmpty ? nil : added.joined(separator: " ")
        }
        // Leaving a field that holds something wrong says so, since Continue stays off without saying why.
        .onChangeCompat(of: isEmailFocused) { if !$0 { flagOnBlur(.email) } }
        .onChangeCompat(of: isPhoneFocused) { if !$0 { flagOnBlur(.phone) } }
        .onChangeCompat(of: isLoading) { loading in
            guard !loading else { return }
            isSkipping = false
            // After this update's other changes have landed, so a server error that came with it is already shown.
            Task { @MainActor in focusStart() }
        }
    }

    // MARK: Fields
    private func field(_ kind: SignupIdentifierKind) -> SignupFormField? {
        fields.first { $0.kind == kind }
    }

    @ViewBuilder
    private func fieldView(_ field: SignupFormField) -> some View {
        switch field.kind {
        case .email:
            LoginEmailField(email: $email, error: emailErrors.shown(server: field.errorMessage),
                            isFocused: $isEmailFocused, onSubmit: { fieldSubmitted(field) }, label: field.label,
                            accessibilityLabel: field.accessibilityLabel, isLocked: field.isLocked,
                            ignoresInput: isLoading)
        case .phone:
            LoginPhoneField(country: $country, number: $number, error: phoneErrors.shown(server: field.errorMessage),
                            isEnabled: !isLoading, isFocused: $isPhoneFocused, onSubmit: { fieldSubmitted(field) },
                            label: field.label, accessibilityLabel: field.accessibilityLabel,
                            isLocked: field.isLocked, ignoresInput: isLoading)
        }
    }

    /// What is under the fields now, for VoiceOver to read when it appears.
    private var shownErrors: [String] {
        fields.compactMap(shownError)
    }

    private func shownError(for field: SignupFormField) -> String? {
        switch field.kind {
        case .email: return emailErrors.shown(server: field.errorMessage)
        case .phone: return phoneErrors.shown(server: field.errorMessage)
        }
    }

    // MARK: Actions

    /// Return on a field: on to the next one that can be edited, or from the last one, on with the form.
    private func fieldSubmitted(_ field: SignupFormField) {
        if let next = draft.nextEditableField(after: field) { focus(next) } else { submit() }
    }

    private func submit() {
        // Return on the keyboard bypasses the button's guards.
        guard !isLoading else { return }
        let draft = self.draft
        guard draft.canContinue else { flagInvalidFields(in: draft); return }
        isSkipping = false
        onSubmit(draft.continueValues)
    }

    // MARK: Focus and format errors

    private func focus(_ field: SignupFormField) {
        switch field.kind {
        case .email: isEmailFocused = true
        case .phone: isPhoneFocused = true
        }
    }

    /// Puts the focus where the user has work: the field with an error, else the one to fill or change.
    private func focusStart() {
        let withError = Set(fields.filter { shownError(for: $0) != nil }.map(\.kind))
        if let field = draft.fieldToFocus(withErrorOn: withError) { focus(field) }
    }

    /// Tells the user what is wrong in every field that holds something wrong, and moves to the first of them.
    private func flagInvalidFields(in draft: SignupFormDraft) {
        for field in fields { flagIfInvalid(field.kind, in: draft) }
        if let field = draft.firstIncompleteField { focus(field) }
    }

    /// Leaving a field: no check while a request runs.
    private func flagOnBlur(_ kind: SignupIdentifierKind) {
        guard !isLoading else { return }
        flagIfInvalid(kind, in: draft)
    }

    private func flagIfInvalid(_ kind: SignupIdentifierKind, in draft: SignupFormDraft) {
        guard let formField = field(kind), let message = draft.validationMessage(for: formField) else { return }
        switch kind {
        case .email: emailErrors.validation = message
        case .phone: phoneErrors.validation = message
        }
    }
}

// MARK: - Previews

#Preview("Both required, empty") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true),
                              SignupFormField(kind: .phone, isRequired: true)],
                     onSubmit: { _ in })
}

#Preview("Both required, filled") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: true, initialValue: "+15551234567")],
                     onSubmit: { _ in })
}

#Preview("Email required, phone optional, phone empty") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false)],
                     onSubmit: { _ in })
}

#Preview("Email required, phone optional, phone filled") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false, initialValue: "+15551234567")],
                     onSubmit: { _ in })
}

#Preview("Email optional, phone required") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: false),
                              SignupFormField(kind: .phone, isRequired: true)],
                     onSubmit: { _ in })
}

#Preview("Email verified, phone to fill") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com",
                                              isLocked: true),
                              SignupFormField(kind: .phone, isRequired: true)],
                     onSubmit: { _ in })
}

#Preview("Phone rejected by the server") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com",
                                              isLocked: true),
                              SignupFormField(kind: .phone, isRequired: true, initialValue: "+15551234567",
                                              errorMessage: SignupFailure.codeNotSent.message(for: .phone))],
                     onSubmit: { _ in })
}

#Preview("Optional phone rejected, can skip") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com",
                                              isLocked: true),
                              SignupFormField(kind: .phone, isRequired: false, initialValue: "+15551234567",
                                              errorMessage: SignupFailure.invalidPhone.message(for: .phone))],
                     onSkip: {}, skipHint: SignupIdentifierKind.phone.skipHint, onSubmit: { _ in })
}

#Preview("Loading") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false, initialValue: "+15551234567")],
                     isLoading: true, onSubmit: { _ in })
}
