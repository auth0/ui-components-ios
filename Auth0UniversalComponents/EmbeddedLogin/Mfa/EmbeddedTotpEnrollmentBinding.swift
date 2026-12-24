import Auth0
import Foundation

/// Setting up an authenticator app over Embedded Login, at the end of a sign-up. The server offers it as one step with
/// nothing to pick, so there is one offer. Setting it up is a request that always answers with the key to show,
/// followed by a check of the first code.
@MainActor
struct EmbeddedTotpEnrollmentBinding: EmbeddedFactorBinding {
    /// The one offer's id. The gate records it when the key is asked for.
    static let offerID = "totpEnrollment:0"

    /// What the server needs to hear to offer the set-up (`enrollTotp`) and to accept the first code (`confirmTotp`).
    var capabilities: [EmbeddedCapability] { [.enrollTotp, .confirmTotp] }

    func offers(in nextActions: [NextAction]) -> [MfaFactorOffer] {
        nextActions.contains { if case .enrollTotp = $0 { return true } else { return false } }
            ? [MfaFactorOffer(id: Self.offerID, factor: .totpEnrollment, label: nil)]
            : []
    }

    func makeFactor(_ services: EmbeddedFactorServices) -> any MfaFactor {
        TotpEnrollmentFactor(transport: EmbeddedTotpEnrollmentTransport(client: services.client,
                                                                        stager: services.stager,
                                                                        gate: services.gate, menu: services.menu))
    }
}

/// `TotpEnrollmentTransport` over the Embedded Authorization loop that offered the set-up.
@MainActor
final class EmbeddedTotpEnrollmentTransport: TotpEnrollmentTransport {
    private let client: EmbeddedAuthClient
    private let stager: EmbeddedMfaStager
    /// Shared with every other factor of this sign-in: one request at a time.
    private let gate: EmbeddedRequestGate
    private let menu: ([NextAction]) -> [MfaFactorOffer]
    /// The key the server issued, kept while the server still waits for its code.
    private var issued: TotpEnrollmentKey?

    init(client: EmbeddedAuthClient, stager: EmbeddedMfaStager, gate: EmbeddedRequestGate,
         menu: @escaping ([NextAction]) -> [MfaFactorOffer]) {
        self.client = client
        self.stager = stager
        self.gate = gate
        self.menu = menu
    }

    func start(while isWanted: () -> Bool = { true }) async throws -> TotpEnrollmentKey {
        // Back on this set-up (the sheet was closed and the row tapped again): the same key, as long as no other
        // request moved the sign-in on. Asking again would be refused, or issue a second secret.
        if let issued, gate.lastChallenge == EmbeddedTotpEnrollmentBinding.offerID { return issued }
        do {
            try await gate.run(challenging: EmbeddedTotpEnrollmentBinding.offerID, while: isWanted) {
                try await client.enrollTotp()
            }
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(_, nextActions) = error.reason else {
                throw EmbeddedMfaErrors.map(error)
            }
            // The key comes with the step that confirms it.
            for case let .confirmTotp(totp) in nextActions {
                // An empty secret is none: there is nothing to type in.
                let secret = totp.secret?.isEmpty == true ? nil : totp.secret
                let key = TotpEnrollmentKey(uri: totp.uri, secret: secret, issuer: totp.issuer,
                                            accountName: totp.accountName)
                issued = key
                return key
            }
            throw MfaError.unexpected(nil)
        }
        // Success here means the loop closed without a key to show; treat it as an error.
        throw MfaError.unexpected(nil)
    }

    func confirm(code: String, while isWanted: () -> Bool = { true }) async throws -> TotpEnrollmentConfirmation {
        do {
            // The server accepted: stage the credentials. The Core says whether the sign-in is still live.
            try stager.stage(try await gate.run(while: isWanted) { try await client.confirmTotp(code) })
            issued = nil
            return .verified
        } catch let error as EmbeddedAuthError {
            guard case let .insufficientAuthorization(reason, nextActions) = error.reason else {
                let failure = EmbeddedMfaErrors.map(error)
                // Only a lost connection leaves the code to be tried again, so only then is the key kept.
                if failure != .network { issued = nil }
                throw failure
            }
            // Wrong code: the flow stays open, so the user can type the app's next one.
            if reason.isWrongCode { return .rejected }
            // Accepted, and the policy asks for more (a recovery code to save).
            issued = nil
            guard case .none = reason else { throw MfaError.unexpected(nil) }
            return .anotherFactor(menu(nextActions))
        }
    }
}
