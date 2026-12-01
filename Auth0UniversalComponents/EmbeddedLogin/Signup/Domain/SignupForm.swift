import Foundation

/// What the sign-up form holds, and what Continue sends. Pure: nothing here talks to the server.
enum SignupForm {

    /// The values in the order they are sent: required before optional, email before phone. An optional value left
    /// empty is dropped, and so is a value for a kind the sign-up doesn't ask for. A required value is kept as it is,
    /// since the form doesn't enable Continue until it is valid. A kind given twice counts once, the first.
    static func queue(_ values: [SignupIdentifierValue], roles: SignupRoles) -> [SignupIdentifierValue] {
        roles.all.compactMap { kind in
            guard let entry = values.first(where: { $0.kind == kind }) else { return nil }
            return roles.required.contains(kind) || !entry.isEmpty ? entry : nil
        }
    }

    /// What Continue sends after an Edit: only the values that differ from what was sent, and never a verified kind.
    /// Sending an identifier again would cancel the code the server already sent for it, so a value that didn't
    /// change stays out. A cleared value has nothing to send either. Keeps the order of `values`. An email is compared
    /// ignoring case, since it is the same address; a phone is compared as it is (it is E.164).
    static func changes(from sent: [SignupIdentifierValue], to values: [SignupIdentifierValue],
                        verified: Set<SignupIdentifierKind>) -> [SignupIdentifierValue] {
        values.filter { entry in
            guard !verified.contains(entry.kind), !entry.isEmpty else { return false }
            guard let previous = sent.first(where: { $0.kind == entry.kind }) else { return true }
            return !previous.isSame(as: entry)
        }
    }
}

private extension SignupIdentifierValue {
    var trimmed: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isEmpty: Bool { trimmed.isEmpty }

    func isSame(as other: SignupIdentifierValue) -> Bool {
        kind == .email ? trimmed.caseInsensitiveCompare(other.trimmed) == .orderedSame : trimmed == other.trimmed
    }
}
