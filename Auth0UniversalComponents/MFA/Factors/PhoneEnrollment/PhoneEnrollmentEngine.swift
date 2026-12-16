import SwiftUI

// The one file that says setting up a phone ends in the phone code step as it is: once a code is on the phone,
// entering it, resending it and its countdown are the sign-in's own `PhoneCodeSession`. Everything else in this
// folder speaks only of enrollment, so changing the engine touches this file alone.

/// How long a code is and how soon another can be sent.
struct PhoneEnrollmentPolicy: Equatable, Sendable {
    var codeLength = 6
    var resendCooldownSeconds = 60

    static let `default` = PhoneEnrollmentPolicy()
}

/// The step after the number was accepted: the code is on the phone and the user types it.
@MainActor
final class PhoneEnrollmentCodeStage {
    private let session: PhoneCodeSession

    init(number: String, canResend: Bool, transport: PhoneEnrollmentTransport, policy: PhoneEnrollmentPolicy,
         clock: MfaClock, host: MfaFactorHost, factor: MfaFactorID) {
        let offer = MfaFactorOffer(id: "\(factor.rawValue):code", factor: factor, label: number)
        session = PhoneCodeSession(
            offer: offer, delivery: .text, transport: Adapter(number: number, transport: transport),
            policy: PhoneCodePolicy(codeLength: policy.codeLength, resendCooldownSeconds: policy.resendCooldownSeconds),
            clock: clock, host: host)
        self.canResend = canResend
    }

    private let canResend: Bool

    var model: (any MfaFactorModel)? { session.model }

    /// The code went out with the number: this step shows it, and "resend" waits out the usual time.
    func start() { session.startAfterSend(canResend: canResend) }
    func deactivate() { session.deactivate() }
    func appBecameActive() { session.appBecameActive() }
    func appBecameInactive() { session.appBecameInactive() }
    func cancelAndWait() async { await session.cancelAndWait() }

    /// Whether `model` is this step's, with a code being checked.
    static func isBusy(_ model: any MfaFactorModel) -> Bool {
        (model as? PhoneCodeChallengeModel)?.isVerifying ?? false
    }

    /// The code step's sheet, or `nil` when `model` isn't this step's.
    static func view(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        (model as? PhoneCodeChallengeModel).map { AnyView(PhoneEnrollmentCodeSheet(model: $0, messages: messages)) }
    }

    /// The phone code step's transport over the enrollment's: the code is already on the phone, so a "send" is a resend
    /// of the same number.
    @MainActor
    private struct Adapter: PhoneCodeTransport {
        let number: String
        let transport: PhoneEnrollmentTransport

        func sendCode(to offer: MfaFactorOffer, while isWanted: () -> Bool) async throws -> PhoneCodeSent {
            switch try await transport.sendCode(to: number, while: isWanted) {
            case let .sent(canResend): return PhoneCodeSent(canResend: canResend)
            case .rejected(.tooManyRequests): throw MfaError.tooManyAttempts
            case .rejected(.invalidNumber): throw MfaError.unexpected(nil)   // the number was accepted a moment ago
            }
        }

        func verify(code: String, for offer: MfaFactorOffer, while isWanted: () -> Bool) async throws
            -> PhoneCodeVerification {
            switch try await transport.verify(code: code, while: isWanted) {
            case .verified: return .verified
            case let .rejected(canResend): return .rejected(canResend: canResend)
            case let .anotherFactor(offers): return .anotherFactor(offers)
            }
        }

        func isCodePending(for offer: MfaFactorOffer) -> Bool { true }
    }
}
