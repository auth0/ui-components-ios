import Foundation

/// Why the server won't send a code to the number the user gave. The flow stays open: they can fix it or wait.
public enum PhoneEnrollmentProblem: Equatable, Sendable {
    /// The number isn't one the server can send to. Ask for another.
    case invalidNumber
    /// Too many messages were sent to this user or this tenant. Wait before trying again.
    case tooManyRequests
}

/// The answer to "send a code to this number".
enum PhoneEnrollmentSend: Equatable, Sendable {
    /// A code is on its way. `canResend` is whether the server will send another to the same number.
    case sent(canResend: Bool)
    case rejected(PhoneEnrollmentProblem)
}

/// The answer to one submitted code.
enum PhoneEnrollmentVerification: Equatable {
    /// Accepted. The transport has already staged the credentials.
    case verified
    /// Wrong code; the user can try again. `canResend` is whether the server still offers a new one.
    case rejected(canResend: Bool)
    /// Accepted, and the server asks for something more before it signs the user in (a recovery code to save).
    case anotherFactor([MfaFactorOffer])
}

/// What setting up a phone needs from a server: send a code to a number, by text or by a call, then check the code the
/// user typed.
///
/// Whoever assembles the flow supplies an implementation (Embedded Login has one). Both calls throw `MfaError` for a
/// failure that is not one of the answers above. `isWanted` is asked again if the request has to wait for its turn;
/// when it says no, nothing is sent.
@MainActor
protocol PhoneEnrollmentTransport {
    /// Sends a code to `number`, by text or by a call (`way`). A resend goes the same way as the first send.
    func sendCode(to number: String, via way: PhoneEnrollmentWay, while isWanted: () -> Bool) async throws
        -> PhoneEnrollmentSend
    func verify(code: String, while isWanted: () -> Bool) async throws -> PhoneEnrollmentVerification
}
