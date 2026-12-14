import Auth0
@testable import Auth0UniversalComponents
import Foundation

/// A passkey offer as the server sends it, and what the sheet answers, for the passkey tests.
enum PasskeyFixtures {
    static let relyingParty = "login.example.com"
    /// "challenge-1", base64url-encoded as the server sends it.
    static let challengeText = "Y2hhbGxlbmdlLTE"
    static let challengeBytes = Data("challenge-1".utf8)

    /// `action:verify:passkey:v1`, with the options the system request is built from.
    static func offer(challenge: String = challengeText, userVerification: String = "preferred",
                      allowCredentials: [String] = []) -> [String: Any] {
        ["action": "action:verify:passkey:v1",
         "authn_params_public_key": [
            "challenge": challenge, "rpId": relyingParty, "timeout": 60_000,
            "userVerification": userVerification,
            "allowCredentials": allowCredentials.map { ["id": $0, "type": "public-key"] }
         ] as [String: Any]]
    }

    /// The menu the SDK reads out of a continuation with `entries`.
    static func nextActions(_ entries: [[String: Any]]) -> [NextAction] {
        guard case let .insufficientAuthorization(_, next) = EmbeddedAuthFixtures.needs(entries).reason else {
            return []
        }
        return next
    }

    static var challenge: PasskeyChallenge { PasskeyChallenge(offeredIn: nextActions([offer()]))! }

    static let registration = PasskeyRegistration(credentialID: Data([9, 8, 7]), clientDataJSON: Data("{}".utf8),
                                                  attestationObject: Data([6, 5]), attachment: .platform)

    static let assertion = PasskeyAssertion(credentialID: Data([1, 2, 3]), userID: Data([4, 5]),
                                            clientDataJSON: Data("{}".utf8), authenticatorData: Data([6]),
                                            signature: Data([7]), attachment: .platform)

    /// The server couldn't verify the passkey; `next` is what it offers instead.
    static func rejected(next: [[String: Any]]) -> EmbeddedAuthError {
        EmbeddedAuthFixtures.needs(next, subReason: "invalid_passkey")
    }

    /// The SDK's own check on the passkey failed: nothing was sent.
    static var invalidInput: EmbeddedAuthError {
        EmbeddedAuthError(info: ["error": "invalid_input", "error_description": "This passkey has no user handle."],
                          statusCode: 0)
    }
}

/// The system sheet, scripted: each request answers the next outcome (the last one repeats), or waits while `holds`.
@MainActor
final class ScriptedPasskeyAuthorizer: PasskeyAuthorizing {
    var outcomes: [PasskeyOutcome] = [.assertion(PasskeyFixtures.assertion)]
    /// What each request to create a passkey answers; the last one repeats.
    var registrationOutcomes: [PasskeyRegistrationOutcome] = [.registration(PasskeyFixtures.registration)]
    private(set) var registrationsRequested: [SignupPasskeyChallenge] = []
    private var pendingRegistration: CheckedContinuation<PasskeyRegistrationOutcome, Never>?
    /// Requests wait for `release()` or `cancel()`.
    var holds = false
    private(set) var requested: [PasskeyChallenge] = []
    private(set) var cancels = 0
    private var pending: CheckedContinuation<PasskeyOutcome, Never>?

    var isShowing: Bool { pending != nil || pendingRegistration != nil }

    func registration(for challenge: SignupPasskeyChallenge) async -> PasskeyRegistrationOutcome {
        registrationsRequested.append(challenge)
        guard holds else { return nextRegistration() }
        return await withCheckedContinuation { pendingRegistration = $0 }
    }

    private func nextRegistration() -> PasskeyRegistrationOutcome {
        registrationOutcomes.count > 1 ? registrationOutcomes.removeFirst() : registrationOutcomes[0]
    }

    func assertion(for challenge: PasskeyChallenge) async -> PasskeyOutcome {
        requested.append(challenge)
        guard holds else { return next() }
        return await withCheckedContinuation { pending = $0 }
    }

    func cancel() {
        cancels += 1
        pending?.resume(returning: .cancelled)
        pending = nil
        pendingRegistration?.resume(returning: .cancelled)
        pendingRegistration = nil
    }

    func release() {
        pending?.resume(returning: next())
        pending = nil
        pendingRegistration?.resume(returning: nextRegistration())
        pendingRegistration = nil
    }

    func untilShowing() async {
        while !isShowing { await Task.yield() }
    }

    private func next() -> PasskeyOutcome {
        outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
    }
}
