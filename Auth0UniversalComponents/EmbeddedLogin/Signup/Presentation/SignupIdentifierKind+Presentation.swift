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
    var codeTitle: String {
        switch self {
        case .email: return "Verify your email"
        case .phone: return "Verify your phone number"
        }
    }

    /// The label of the code field, in the same words.
    var codeFieldLabel: String {
        switch self {
        case .email: return "Email verification code"
        case .phone: return "Phone verification code"
        }
    }

    /// The toast on the next identifier's screen once this kind's code is accepted.
    var verifiedToast: String {
        switch self {
        case .email: return "Email verified"
        case .phone: return "Phone number verified"
        }
    }
}

extension SignupCodeStep {
    /// What is under the digits: the failure of the last request, or that the code expired when the screen is back
    /// (after Edit, or Try again) and the failure that said so is gone. Without it the screen would be expired, with
    /// Verify off and nothing to say why.
    func message(failure: SignupFailure?) -> String? {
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
    var subtitle: String {
        let prefix = delivery == .voice ? "Called" : "Sent to"
        return "\(prefix) \(challenge.sentTo ?? identifier.value)"
    }
}

extension SignupStep {
    /// What VoiceOver reads once the screen is up, beyond its heading: why a sign-up failed, which identifiers are
    /// already verified when the form comes back after an Edit, and what the server turned down on it. `nil` when
    /// the heading says it all.
    var spokenAfterHeading: String? {
        switch self {
        case let .failed(message, _): return message
        case let .collectForm(form):
            let verified = form.fields.filter(\.isLocked).map { "your \($0.kind.fullNoun)" }
            var spoken = verified.isEmpty ? [] : ["Verified: \(verified.joined(separator: " and "))."]
            spoken += form.fields.compactMap { $0.error?.message(for: $0.kind) }
            return spoken.isEmpty ? nil : spoken.joined(separator: " ")
        default: return nil
        }
    }
}
