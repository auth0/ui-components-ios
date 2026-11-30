import SwiftUI

/// The sign-up form for two identifiers: an Email and a Phone field, each marked required (`*`) or "(Optional)", and
/// Continue under them. When a field is optional, "Skip for now" offers to go on without it.
///
/// The screen shows the fields in the order it is given and never reorders them. The coordinator gives email first
/// (required before optional, email before phone when equal, as the design shows Email above Phone).
///
/// Holds no flow: it renders the fields, checks their format with `SignupFormDraft`, and hands the values to
/// `onContinue` or `onSkip`. Continue is off until every required field is good and any optional one that is filled is
/// good too, and while a request runs. Return moves to the next field that can be edited; from the last one it goes
/// on with the form, and tells the user what is wrong if Continue is off. The phone keypad has no Return key, so
/// that field has a button over the keyboard that does the same. A verified field is read-only content with a check
/// mark. The focus goes to the field with an error, else the one to fill or change, when the screen appears and when
/// a request ends. While a request runs the fields ignore input but keep the focus.
struct SignupFormScreen: View {
    let fields: [SignupFormField]
    let isLoading: Bool
    /// Replaces the title. `nil` is the entry's sign-up title ("Create your account" by default).
    let title: String?
    /// Receives the values of the fields that hold one, in the order of `fields`: locked and required ones always,
    /// optional ones only when filled.
    let onContinue: ([SignupIdentifierValue]) -> Void
    /// Receives only the required and locked values: the optional fields are left out.
    let onSkip: ([SignupIdentifierValue]) -> Void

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
    /// What the last tap asked for, so only that button answers the request in flight.
    @State private var pending: Pending?
    @FocusState private var isEmailFocused: Bool
    @FocusState private var isPhoneFocused: Bool

    private enum Pending { case continuing, skipping }

    init(fields: [SignupFormField], isLoading: Bool = false, title: String? = nil,
         onContinue: @escaping ([SignupIdentifierValue]) -> Void,
         onSkip: @escaping ([SignupIdentifierValue]) -> Void = { _ in }) {
        self.fields = fields
        self.isLoading = isLoading
        self.title = title
        self.onContinue = onContinue
        self.onSkip = onSkip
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
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: title ?? entry.messages.signUpTitle)

            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                ForEach(fields, id: \.kind) { field in
                    fieldView(field)
                        .submitLabel(draft.returnKey(for: field) == .next ? .next : .continue)
                }
            }

            // Off while any request runs, but not dimmed while it is the one showing progress.
            LoginPrimaryButton("Continue", isLoading: isLoading && pending != .skipping,
                               isEnabled: draft.canContinue && !isLoading, action: submit)
                .accessibilityHint(draft.canContinue ? "" : SignupFormDraft.continueDisabledHint)
                .padding(.top, theme.spacing.xl)

            if draft.hasOptionalField {
                LoginSkipButton(hint: draft.skipHint, isLoading: isLoading && pending == .skipping,
                                isEnabled: draft.canSkip && !isLoading, action: skip)
                    .padding(.top, theme.spacing.xs)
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
            forgetStaleTap()
        }
        .onChangeCompat(of: number) { typed in
            let formatted = PhoneNumberFormatter.format(typed, mask: country?.format)
            // Setting it comes back here once more, with nothing left to format.
            guard formatted == typed else { number = formatted; return }
            phoneErrors.userEdited()
            forgetStaleTap()
        }
        // A new country brings its own mask, and can make a rejected number right.
        .onChangeCompat(of: country?.flag) { _ in
            number = LoginPhoneForm.reformatted(number, for: country)
            phoneErrors.userEdited()
        }
        .onChangeCompat(of: fields.map(\.errorMessage)) { _ in
            if fields.first(where: { $0.kind == .email })?.errorMessage != nil { emailErrors.serverReported() }
            if fields.first(where: { $0.kind == .phone })?.errorMessage != nil { phoneErrors.serverReported() }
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
            pending = nil
            // After this update's other changes have landed, so a server error that came with it is already shown.
            Task { @MainActor in focusStart() }
        }
    }

    // MARK: Fields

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
                            isLocked: field.isLocked, ignoresInput: isLoading,
                            returnKeyTitle: draft.returnKey(for: field).title)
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
        guard draft.canContinue else { flagInvalidFields(); return }
        pending = .continuing
        onContinue(draft.continueValues)
    }

    private func skip() {
        guard !isLoading, draft.canSkip else { return }
        pending = .skipping
        onSkip(draft.skipValues)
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

    /// A tap the coordinator ignored never ends in a request, so it must not hold back later checks.
    private func forgetStaleTap() {
        if !isLoading { pending = nil }
    }

    /// Tells the user what is wrong in every field that holds something wrong, and moves to the first of them.
    private func flagInvalidFields() {
        for field in fields { flagIfInvalid(field.kind) }
        if let field = draft.firstIncompleteField { focus(field) }
    }

    /// Leaving a field: no check while a request runs, nor for an optional field that "Skip for now" drops.
    private func flagOnBlur(_ kind: SignupIdentifierKind) {
        let isDropped = pending == .skipping && fields.first { $0.kind == kind }?.isRequired == false
        guard !isLoading, !isDropped else { return }
        flagIfInvalid(kind)
    }

    private func flagIfInvalid(_ kind: SignupIdentifierKind) {
        guard let field = fields.first(where: { $0.kind == kind }),
              let message = draft.validationMessage(for: field) else { return }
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
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Both required, filled") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: true, initialValue: "+15551234567")],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Email required, phone optional, phone empty") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false)],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Email required, phone optional, phone filled") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false, initialValue: "+15551234567")],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Email optional, phone required") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: false),
                              SignupFormField(kind: .phone, isRequired: true)],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Email verified, phone to fill") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com",
                                              isLocked: true),
                              SignupFormField(kind: .phone, isRequired: true)],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Phone rejected by the server") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com",
                                              isLocked: true),
                              SignupFormField(kind: .phone, isRequired: true, initialValue: "+15551234567",
                                              errorMessage: SignupFailure.codeNotSent.message(for: .phone))],
                     onContinue: { _ in }, onSkip: { _ in })
}

#Preview("Loading") {
    SignupFormScreen(fields: [SignupFormField(kind: .email, isRequired: true, initialValue: "sarah.doe@example.com"),
                              SignupFormField(kind: .phone, isRequired: false, initialValue: "+15551234567")],
                     isLoading: true, onContinue: { _ in }, onSkip: { _ in })
}
