import Foundation

/// Runs the set-up of an authenticator app from "asking for the key" to "first code accepted": one request at a time.
/// It owns everything about the set-up; the Core only hears the result.
@MainActor
final class TotpEnrollmentSession: MfaFactorSession {
    private var state = TotpEnrollmentState()
    private let transport: TotpEnrollmentTransport
    private weak var host: MfaFactorHost?
    private var inFlight: Task<Void, Never>?
    /// Set when the flow is over: nothing more is reported or sent.
    private var isStopped = false

    init(transport: TotpEnrollmentTransport, host: MfaFactorHost) {
        self.transport = transport
        self.host = host
    }

    var model: (any MfaFactorModel)? {
        guard !state.isWaitingForFirstKey else { return nil }
        return TotpEnrollmentModel(
            step: state.step, key: state.key, codeLength: TotpEnrollmentMachine.codeLength, isBusy: state.isBusy,
            isCodeRejected: state.isCodeRejected, requestError: state.requestError,
            showKey: MfaAction<Void> { [weak self] in self?.send(.showKey) },
            showScan: MfaAction<Void> { [weak self] in self?.send(.showScan) },
            proceed: MfaAction<Void> { [weak self] in self?.send(.proceed) },
            submit: MfaAction<String> { [weak self] in self?.send(.submit(code: $0)) },
            retry: MfaAction<Void> { [weak self] in self?.send(.begin) },
            switchFactor: MfaAction<Void> { [weak self] in self?.switchFactor() },
            cancel: MfaAction<Void> { [weak self] in self?.host?.cancel() })
    }

    /// Goes back to the list, except while a request runs: the sheet is locked then, and a late call (the close
    /// button's, a Switch Control tap) must not leave the answer with nowhere to land.
    private func switchFactor() {
        guard state.canLeave else { return }
        host?.switchFactor()
    }

    func start() { send(.begin) }
    func deactivate() { send(.deactivate) }

    // Nothing is polled or timed, so the app going away changes nothing.
    func appBecameActive() {}
    func appBecameInactive() {}

    func cancelAndWait() async {
        isStopped = true
        await inFlight?.value
    }

    private var isWanted: Bool { !isStopped && state.isActive }

    private func send(_ event: TotpEnrollmentEvent) {
        guard !isStopped else { return }
        let (next, effects) = TotpEnrollmentMachine.reduce(state, event)
        state = next
        effects.forEach(run)
        host?.modelDidChange()
    }

    private func run(_ effect: TotpEnrollmentEffect) {
        switch effect {
        case .requestKey:
            requestKey()
        case let .confirm(code):
            confirm(code)
        case let .report(report):
            switch report {
            case .completed: host?.completed()
            case let .anotherFactor(offers): host?.needsAnotherFactor(offers)
            case let .failed(error): host?.failed(error)
            }
        }
    }

    /// Cancelling a Task doesn't cancel its HTTP call, so `cancelAndWait` waits for this one.
    private func requestKey() {
        inFlight = Task { [weak self] in
            guard let self, self.isWanted else { return }
            do {
                self.send(.started(try await self.transport.start(while: { self.isWanted })))
            } catch is CancellationError {
                return                                       // the user left while it waited for its turn
            } catch {
                self.send(.startFailed(.from(error)))
            }
        }
    }

    private func confirm(_ code: String) {
        inFlight = Task { [weak self] in
            guard let self, self.isWanted else { return }
            do {
                self.send(.confirmed(try await self.transport.confirm(code: code, while: { self.isWanted })))
            } catch is CancellationError {
                return
            } catch {
                self.send(.confirmFailed(.from(error)))
            }
        }
    }
}
