@testable import Auth0UniversalComponents
import Foundation

/// In-memory `AuthInteracting` with scripted responses; records every call it receives.
/// An unscripted call throws `ScriptedAuthError.notScripted`. Calls in `held` suspend until `release(_:)`.
@MainActor
final class ScriptedAuthInteractor: AuthInteracting {

    enum Call: Hashable {
        case discover, identify, startOTP, verifyOTP, verifyPassword, passkeyChallenge, verifyPasskey
    }

    enum Request: Equatable {
        case discover
        case startOTP(connection: String, identifier: LoginIdentifier, method: CodeDelivery? = nil)
        case verifyOTP(code: String)
        case identify(connection: String, identifier: LoginIdentifier)
        case verifyPassword(String)
        case passkeyChallenge
        case verifyPasskey(PasskeyAssertion)

        /// The call's name, for tests that check the order of calls.
        var name: String {
            switch self {
            case .discover: return "discover"
            case .identify: return "identify"
            case .startOTP: return "startOTP"
            case .verifyOTP: return "verifyOTP"
            case .verifyPassword: return "verifyPassword"
            case .passkeyChallenge: return "passkeyChallenge"
            case .verifyPasskey: return "verifyPasskey"
            }
        }
    }

    enum ScriptedAuthError: LocalizedError, Equatable {
        case notScripted(String)
        case scripted(message: String)

        var errorDescription: String? {
            switch self {
            case let .notScripted(call): return "\(call) was not scripted"
            case let .scripted(message): return message
            }
        }
    }

    private(set) var receivedRequests: [Request] = []

    var discoverResult: Result<[LoginOption], Error>?
    var startOTPResult: Result<Void, Error>?
    /// What a successful `startOTP` says the code went to (the server's masked number).
    var startOTPSentTo: String?
    /// How the number just identified can be sent its code, for a phone; nothing, unless a test says otherwise. A
    /// successful `startOTP` sends the way it was asked for, else the first of these, as the real one does.
    var deliveryChoiceResult: DeliveryChoice?
    var verifyOTPResult: Result<AuthProgress, Error>?
    /// What the server offers once it has the email, number or username. A code only, unless a test says otherwise.
    var identifyResult: Result<IdentifierOutcome, Error>? = .success(.codeOffered(canUsePassword: false))
    var verifyPasswordResult: Result<AuthProgress, Error>?
    /// The passkey the server offers when the button is tapped; one per tap, the last one repeating.
    var passkeyChallengeResults: [Result<PasskeyChallenge?, Error>] = []
    var verifyPasskeyResult: Result<AuthProgress, Error>?

    var held: Set<Call> = []
    private var gates: [Call: CheckedContinuation<Void, Never>] = [:]

    init(
        discover: Result<[LoginOption], Error>? = nil,
        startOTP: Result<Void, Error>? = nil,
        verifyOTP: Result<AuthProgress, Error>? = nil
    ) {
        self.discoverResult = discover
        self.startOTPResult = startOTP
        self.verifyOTPResult = verifyOTP
    }

    func discover() async throws -> [LoginOption] {
        receivedRequests.append(.discover)
        await gate(.discover)
        return try resolve(discoverResult, call: "discover")
    }

    @discardableResult
    func startOTP(connection: String, identifier: LoginIdentifier, method: CodeDelivery?) async throws -> CodeSent {
        receivedRequests.append(.startOTP(connection: connection, identifier: identifier, method: method))
        await gate(.startOTP)
        try resolve(startOTPResult, call: "startOTP")
        return CodeSent(destination: startOTPSentTo, method: method ?? deliveryChoiceResult?.ways.first ?? .text)
    }

    func deliveryChoice(for identifier: LoginIdentifier) -> DeliveryChoice? {
        if case .phone = identifier { deliveryChoiceResult } else { nil }
    }

    func verifyOTP(code: String) async throws -> AuthProgress {
        receivedRequests.append(.verifyOTP(code: code))
        await gate(.verifyOTP)
        return try resolve(verifyOTPResult, call: "verifyOTP")
    }

    func identify(connection: String, identifier: LoginIdentifier) async throws -> IdentifierOutcome {
        receivedRequests.append(.identify(connection: connection, identifier: identifier))
        await gate(.identify)
        return try resolve(identifyResult, call: "identify")
    }

    func verifyPassword(_ password: String) async throws -> AuthProgress {
        receivedRequests.append(.verifyPassword(password))
        await gate(.verifyPassword)
        return try resolve(verifyPasswordResult, call: "verifyPassword")
    }

    func passkeyChallenge() async throws -> PasskeyChallenge? {
        receivedRequests.append(.passkeyChallenge)
        await gate(.passkeyChallenge)
        let next = passkeyChallengeResults.count > 1 ? passkeyChallengeResults.removeFirst()
            : passkeyChallengeResults.first
        return try resolve(next, call: "passkeyChallenge")
    }

    func verifyPasskey(_ assertion: PasskeyAssertion) async throws -> AuthProgress {
        receivedRequests.append(.verifyPasskey(assertion))
        await gate(.verifyPasskey)
        return try resolve(verifyPasskeyResult, call: "verifyPasskey")
    }

    /// Suspends until `call` is held at its gate.
    func waitUntilHeld(_ call: Call) async {
        while gates[call] == nil { await Task.yield() }
    }

    func release(_ call: Call) {
        held.remove(call)
        gates.removeValue(forKey: call)?.resume()
    }

    private func gate(_ call: Call) async {
        guard held.contains(call) else { return }
        await withCheckedContinuation { gates[call] = $0 }
    }

    @discardableResult
    private func resolve<T>(_ result: Result<T, Error>?, call: String) throws -> T {
        guard let result else { throw ScriptedAuthError.notScripted(call) }
        return try result.get()
    }
}
