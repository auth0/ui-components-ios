import Auth0
import Foundation

/// A recovery code over Embedded Login. The server offers it as a step with nothing to pick, so there is one offer.
@MainActor
struct EmbeddedRecoveryCodeBinding: EmbeddedFactorBinding {
    var capabilities: [EmbeddedCapability] { [.verifyRecoveryCode, .confirmRecoveryCode] }

    func offers(in nextActions: [NextAction]) -> [MfaFactorOffer] {
        nextActions.contains { if case .verifyRecoveryCode = $0 { return true } else { return false } }
            ? [MfaFactorOffer(id: "recovery_code:0", factor: .recoveryCode, label: nil)]
            : []
    }

    func makeFactor(_ services: EmbeddedFactorServices) -> any MfaFactor {
        RecoveryCodeFactor(transport: EmbeddedRecoveryCodeTransport(client: services.client, stager: services.stager,
                                                                    gate: services.gate, menu: services.menu))
    }
}

/// `RecoveryCodeTransport` over the Embedded Authorization loop that ran the first factor.
@MainActor
final class EmbeddedRecoveryCodeTransport: RecoveryCodeTransport {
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

    func verify(code: String, while isWanted: () -> Bool = { true }) async throws -> RecoveryCodeVerification {
        do {
            try await gate.run(while: isWanted) { try await client.verifyRecoveryCode(code) }
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(reason, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            // Accepted: the server asks for the new code to be confirmed next.
            for case let .confirmRecoveryCode(newCode) in nextActions { return .rotated(newCode: newCode) }
            // The one list of wrong-code answers, shared with every other code check.
            if reason.isWrongCode { return .rejected }
            throw MfaError.unexpected(nil)
        }
        // Success here means the loop closed without a new code to save; treat it as an error.
        throw MfaError.unexpected(nil)
    }

    /// Setting a code up: the server hands the new code over, to be saved and then confirmed.
    func start(while isWanted: () -> Bool = { true }) async throws -> String {
        do {
            try await gate.run(while: isWanted) { try await client.enrollRecoveryCode() }
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(_, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            // The new code comes with the step that confirms it.
            for case let .confirmRecoveryCode(newCode) in nextActions { return newCode }
            throw MfaError.unexpected(nil)
        }
        // Success here means the loop closed without a code to save; treat it as an error.
        throw MfaError.unexpected(nil)
    }

    func confirm(while isWanted: () -> Bool = { true }) async throws -> RecoveryCodeConfirmation {
        do {
            // The server accepted: stage the credentials. The Core says whether the sign-in is still live.
            try stager.stage(try await gate.run(while: isWanted) { try await client.confirmRecoveryCode() })
            return .verified
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(reason, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            // Accepted, and the policy asks for another factor.
            guard case .none = reason else { throw MfaError.unexpected(nil) }
            return .anotherFactor(menu(nextActions))
        }
    }
}

/// Saving a recovery code the server asks for once a factor is set up. There is nothing to choose: one offer starts it,
/// and the server's next answer is the code to save. It runs on the recovery code factor, which already shows a new
/// code and confirms it.
@MainActor
struct EmbeddedRecoveryCodeEnrollmentBinding: EmbeddedFactorBinding {
    var capabilities: [EmbeddedCapability] { [.enrollRecoveryCode, .confirmRecoveryCode] }

    func offers(in nextActions: [NextAction]) -> [MfaFactorOffer] {
        nextActions.contains { if case .enrollRecoveryCode = $0 { return true } else { return false } }
            ? [MfaFactorOffer(id: "recovery_code_enrollment:0", factor: .recoveryCodeEnrollment, label: nil)]
            : []
    }

    func makeFactor(_ services: EmbeddedFactorServices) -> any MfaFactor {
        RecoveryCodeFactor(transport: EmbeddedRecoveryCodeTransport(client: services.client, stager: services.stager,
                                                                    gate: services.gate, menu: services.menu),
                           settingUp: true)
    }
}
