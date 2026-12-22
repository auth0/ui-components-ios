import SwiftUI

// The one file that says setting up a phone ends in the phone code step as it is: once a code is on the phone,
// entering it, resending it and its countdown are the sign-in's own `PhoneCodeSession`. Everything else in this
// folder speaks only of enrollment, so changing the engine touches this file alone.

extension PhoneEnrollmentWay {
    /// What the phone code step calls this way. The rest of the folder never names the phone code engine
    /// (`ArchitectureTests` checks), so the mapping lives here, in the seam.
    var delivery: PhoneCodeDelivery {
        switch self {
        case .text: return .text
        case .voice: return .voice
        }
    }
}

/// How long a code is and how soon another can be sent.
struct PhoneEnrollmentPolicy: Equatable, Sendable {
    var codeLength = 6
    var resendCooldownSeconds = 60

    static let `default` = PhoneEnrollmentPolicy()
}

/// When a code was last sent to each number during this sign-in. The factor holds one for all of its sessions: the
/// wait before another code can't live in a sheet, because the sheet can be closed and opened again.
@MainActor
final class PhoneEnrollmentSendLedger {
    fileprivate let engine: PhoneCodeSendLedger

    init(now: @escaping () -> Date = Date.init) {
        engine = PhoneCodeSendLedger(now: now)
    }

    /// Whether a code went to this number a moment ago, so that sending another would skip the wait.
    func isWaiting(for number: String, cooldownSeconds: Int) -> Bool {
        engine.earlier(number, cooldownSeconds: cooldownSeconds) != nil
    }

    /// The server sent a code to this number: the wait counts from now.
    func sent(_ number: String, canResend: Bool) {
        engine.sent(number, canResend: canResend)
    }
}

/// The step after the number was accepted: the code is on the phone, texted or called, and the user types it.
@MainActor
final class PhoneEnrollmentCodeStage {
    private let session: PhoneCodeSession

    /// `way` is how the code went: it words the step ("texted" or "called") and is how a resend goes too.
    init(number: String, way: PhoneEnrollmentWay, canResend: Bool, transport: PhoneEnrollmentTransport,
         policy: PhoneEnrollmentPolicy, clock: MfaClock, host: MfaFactorHost, factor: MfaFactorID,
         ledger: PhoneEnrollmentSendLedger) {
        // The number is the offer's id: the ledger keeps the wait per id, so a resend here restarts the wait for this
        // number, the same one the number step checks before it sends.
        let offer = MfaFactorOffer(id: number, factor: factor, label: number)
        session = PhoneCodeSession(
            offer: offer, delivery: way.delivery, transport: Adapter(number: number, way: way, transport: transport),
            policy: PhoneCodePolicy(codeLength: policy.codeLength, resendCooldownSeconds: policy.resendCooldownSeconds),
            clock: clock, host: host, ledger: ledger.engine)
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

    /// Whether `model` is this step's, with a request running: a code being checked, or a new one being sent. Leaving
    /// while a resend runs would drop its answer and still send the text or call, with no countdown to show for it.
    static func isBusy(_ model: any MfaFactorModel) -> Bool {
        guard let code = model as? PhoneCodeChallengeModel else { return false }
        return code.isVerifying || code.isResending
    }

    /// The code step's sheet, or `nil` when `model` isn't this step's.
    static func view(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        (model as? PhoneCodeChallengeModel).map { AnyView(PhoneEnrollmentCodeSheet(model: $0, messages: messages)) }
    }

    /// The phone code step's transport over the enrollment's: the code is already on the phone, so a "send" is a resend
    /// of the same number, the same way.
    @MainActor
    private struct Adapter: PhoneCodeTransport {
        let number: String
        let way: PhoneEnrollmentWay
        let transport: PhoneEnrollmentTransport

        func sendCode(to offer: MfaFactorOffer, while isWanted: () -> Bool) async throws -> PhoneCodeSent {
            switch try await transport.sendCode(to: number, via: way, while: isWanted) {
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
