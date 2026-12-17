import Auth0
import Foundation

/// Setting up a phone for texted codes over Embedded Login, at the end of a sign-up. The server offers it as one step
/// with the delivery methods it can use; the app only offers the text, so there is one offer.
@MainActor
struct EmbeddedPhoneEnrollmentBinding: EmbeddedFactorBinding {
    /// The code's length and resend wait. Tests shorten it.
    var policy = PhoneEnrollmentPolicy.default

    init(policy: PhoneEnrollmentPolicy = .default) {
        self.policy = policy
    }

    /// `.verifyOTP` is how the server asks for the code it just sent.
    var capabilities: [EmbeddedCapability] { [.enrollPhone, .verifyOTP] }

    func offers(in nextActions: [NextAction]) -> [MfaFactorOffer] {
        let canText = nextActions.contains { action in
            if case let .enrollPhone(methods) = action { return methods.contains(.text) }
            return false
        }
        return canText ? [MfaFactorOffer(id: "phoneEnrollment:0", factor: .phoneEnrollment, label: nil)] : []
    }

    func makeFactor(_ services: EmbeddedFactorServices) -> any MfaFactor {
        PhoneEnrollmentFactor(transport: EmbeddedPhoneEnrollmentTransport(client: services.client,
                                                                          stager: services.stager,
                                                                          gate: services.gate, menu: services.menu),
                              policy: policy)
    }
}

/// `PhoneEnrollmentTransport` over the Embedded Authorization loop that offered the setup.
@MainActor
final class EmbeddedPhoneEnrollmentTransport: PhoneEnrollmentTransport {
    private let client: EmbeddedAuthClient
    private let stager: EmbeddedMfaStager
    /// Shared with every other factor of this sign-in: one request at a time.
    private let gate: EmbeddedRequestGate
    private let menu: ([NextAction]) -> [MfaFactorOffer]

    init(client: EmbeddedAuthClient, stager: EmbeddedMfaStager, gate: EmbeddedRequestGate,
         menu: @escaping ([NextAction]) -> [MfaFactorOffer]) {
        self.client = client
        self.stager = stager
        self.gate = gate
        self.menu = menu
    }

    func sendCode(to number: String, while isWanted: () -> Bool = { true }) async throws -> PhoneEnrollmentSend {
        do {
            try await gate.run(challenging: "phoneEnrollment:0", while: isWanted) {
                try await client.enrollPhone(number, deliveryMethod: .text)
            }
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(reason, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            switch reason {
            case .invalidPhone: return .rejected(.invalidNumber)
            case .tooManyRequests: return .rejected(.tooManyRequests)
            // The text went out when the server asks for the code next. The same number can be sent to again.
            case .none:
                guard asksForCode(in: nextActions) else { throw MfaError.unexpected(nil) }
                return .sent(canResend: true)
            default: throw MfaError.unexpected(nil)
            }
        }
        // Success here means the loop closed without asking for a code; treat it as an error.
        throw MfaError.unexpected(nil)
    }

    func verify(code: String, while isWanted: () -> Bool = { true }) async throws -> PhoneEnrollmentVerification {
        do {
            // The server accepted: stage the credentials. The Core says whether the sign-in is still live.
            try stager.stage(try await gate.run(while: isWanted) { try await client.verifyOtp(code, type: .oob) })
            return .verified
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(reason, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            // Wrong code: the user can try again, and ask for a new one.
            if reason.isWrongCode { return .rejected(canResend: true) }
            // The code timed out: the code step says so, and a new one (Resend) is the way on. The session is kept.
            if case .enrollmentExpired = reason { throw MfaError.tokenExpired }
            // Accepted, and the server asks for more (a recovery code to save).
            if case .none = reason { return .anotherFactor(menu(nextActions)) }
            throw MfaError.unexpected(nil)
        }
    }

    private func asksForCode(in nextActions: [NextAction]) -> Bool {
        nextActions.contains { if case .verifyOTP(.sms, _) = $0 { return true } else { return false } }
    }
}
