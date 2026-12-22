import SwiftUI

// How the sign-up's kinds and codes are drawn with the login's own screens. Adding a kind adds a case here, and the
// compiler asks for it.

extension SignupIdentifierKind {
    /// The login field that collects this kind.
    var channel: LoginChannel {
        switch self {
        case .email: return .email
        case .phone: return .phone
        }
    }
}

extension SignupIdentifierKind {
    /// The title of this kind's code screen, so the user knows which of two codes it asks for.
    var codeTitle: Auth0Text {
        switch self {
        case .email: return .signup.code.title.email
        case .phone: return .signup.code.title.phone
        }
    }

    /// The label of the code field, in the same words.
    var codeFieldLabel: Auth0Text {
        switch self {
        case .email: return .signup.code.fieldLabel.email
        case .phone: return .signup.code.fieldLabel.phone
        }
    }

    /// The toast on the next identifier's screen once this kind's code is accepted.
    var verifiedToast: Auth0Text {
        switch self {
        case .email: return .signup.code.verifiedToast.email
        case .phone: return .signup.code.verifiedToast.phone
        }
    }
}

extension SignupCodeStep {
    /// What is under the digits: the failure of the last request, or that the code expired when the screen is back
    /// (after Edit, or Try again) and the failure that said so is gone. Without it the screen would be expired, with
    /// Verify off and nothing to say why.
    func message(failure: SignupFailure?) -> Auth0Text? {
        if let failure { return failure.message(for: identifier.kind) }
        return isExpired ? SignupFailure.codeExpired.message(for: identifier.kind) : nil
    }
}

extension SignupIdentifierValue {
    /// What was typed, as the login's entry screen takes it back.
    var loginIdentifier: LoginIdentifier {
        switch kind {
        case .email: return .email(value)
        case .phone: return .phone(value)
        }
    }
}

extension SignupCodeStep {
    /// Under the title: where the code went. An email shows what was typed; a phone, the number as the server masked
    /// it, and a call says so.
    var subtitle: Auth0Text {
        let destination = challenge.sentTo ?? identifier.value
        return delivery == .voice ? .signup.code.subtitle.called(destination)
            : .signup.code.subtitle.sentTo(destination)
    }
}

extension SignupStep {
    /// What VoiceOver reads once the screen is up, beyond its heading: why a sign-up failed, which identifiers are
    /// already verified when the form comes back after an Edit, and what the server turned down on it. `nil` when
    /// the heading says it all.
    func spokenAfterHeading(_ strings: Auth0Strings) -> String? {
        switch self {
        case let .failed(message, _): return strings(message)
        case let .collectForm(form):
            let verified = form.fields.filter(\.isLocked).map { field -> String in
                switch field.kind {
                case .email: return strings(.signup.form.verified.email)
                case .phone: return strings(.signup.form.verified.phone)
                }
            }
            var spoken = verified.isEmpty ? [] : [
                strings(.signup.form.verified.spoken(verified.joined(separator: strings(.signup.form.verified.and))))
            ]
            spoken += form.fields.compactMap { field in field.error.map { strings($0.message(for: field.kind)) } }
            return spoken.isEmpty ? nil : spoken.joined(separator: " ")
        default: return nil
        }
    }
}
