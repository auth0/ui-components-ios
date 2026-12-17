import Foundation

/// Runs one recovery code from "typed" to "verified": the check, the new code to save, and its confirmation.
@MainActor
final class RecoveryCodeSession: MfaFactorSession {
    private var state = RecoveryCodeState()
    private let transport: RecoveryCodeTransport
    private weak var host: MfaFactorHost?
    private var inFlight: Task<Void, Never>?
    /// Set when the flow is over: nothing more is sent or reported.
    private var isStopped = false

    /// A recovery code is being set up: the server is asked for the code to save before anything is shown.
    private let isSettingUp: Bool

    init(transport: RecoveryCodeTransport, host: MfaFactorHost, isSettingUp: Bool = false) {
        self.transport = transport
        self.host = host
        self.isSettingUp = isSettingUp
    }

    var model: (any MfaFactorModel)? {
        // Nothing to show until the code to save is here, unless asking for it already failed: then the sheet stays,
        // with its button spinning while the next ask is in flight.
        if state.phase == .fetching && !state.fetchFailed { return nil }
        let isRequestInFlight = [.verifying, .confirming, .fetching].contains(state.phase)
        return RecoveryCodeChallengeModel(
            newCode: state.newCode, isVerifying: isRequestInFlight,
            isCodeRejected: state.isCodeRejected, requestError: state.requestError, canSwitch: host?.canSwitch ?? false,
            submit: MfaAction<String> { [weak self] in self?.send(.submit($0)) },
            confirm: MfaAction<Void> { [weak self] in self?.send(.confirm) },
            switchFactor: MfaAction<Void> { [weak self] in self?.host?.switchFactor() },
            cancel: MfaAction<Void> { [weak self] in self?.host?.cancel() },
            retry: isSettingUp ? MfaAction<Void> { [weak self] in self?.send(.begin) } : .none)
    }

    func start() {
        if isSettingUp { send(.begin) } else { host?.modelDidChange() }
    }
    func deactivate() { send(.deactivate) }
    func appBecameActive() {}
    func appBecameInactive() {}

    func cancelAndWait() async {
        isStopped = true
        await inFlight?.value
    }

    private var isWanted: Bool { !isStopped && state.isActive }

    private func send(_ event: RecoveryCodeEvent) {
        guard !isStopped else { return }
        let (next, effects) = RecoveryCodeMachine.reduce(state, event)
        state = next
        effects.forEach(run)
        host?.modelDidChange()
    }

    private func run(_ effect: RecoveryCodeEffect) {
        switch effect {
        case .fetch:
            request { session in .fetched(newCode: try await session.transport.start(while: { session.isWanted })) }
        case let .verify(code):
            request { session in
                .verified(try await session.transport.verify(code: code, while: { session.isWanted }))
            }
        case .confirm:
            request { session in .confirmed(try await session.transport.confirm(while: { session.isWanted })) }
        case let .report(report):
            switch report {
            case .completed: host?.completed()
            case let .anotherFactor(offers): host?.needsAnotherFactor(offers)
            case let .failed(error): host?.failed(error)
            }
        }
    }

    /// Cancelling a Task doesn't cancel its HTTP call, so `cancelAndWait` waits for this one.
    private func request(_ call: @escaping (RecoveryCodeSession) async throws -> RecoveryCodeEvent) {
        inFlight = Task { [weak self] in
            guard let self, isWanted else { return }
            do {
                send(try await call(self))
            } catch is CancellationError {
                return                                       // the user left while it waited for its turn
            } catch {
                send(.failed(.from(error)))
            }
        }
    }
}
