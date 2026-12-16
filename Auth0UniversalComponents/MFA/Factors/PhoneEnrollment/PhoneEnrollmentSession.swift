import Foundation

/// Runs the setting up of a phone, from "which number" to "verified": the number step, then the code step. It owns
/// everything about both; the Core only hears the result.
@MainActor
final class PhoneEnrollmentSession: MfaFactorSession {
    private var state = PhoneEnrollmentState()
    private let factor: MfaFactorID
    private let transport: PhoneEnrollmentTransport
    private let policy: PhoneEnrollmentPolicy
    private let clock: MfaClock
    private weak var host: MfaFactorHost?
    private var codeStage: PhoneEnrollmentCodeStage?
    private var inFlight: Task<Void, Never>?
    /// Set when the flow is over: nothing more is reported or sent.
    private var isStopped = false

    init(factor: MfaFactorID, transport: PhoneEnrollmentTransport, policy: PhoneEnrollmentPolicy, clock: MfaClock,
         host: MfaFactorHost) {
        self.factor = factor
        self.transport = transport
        self.policy = policy
        self.clock = clock
        self.host = host
    }

    var model: (any MfaFactorModel)? {
        if state.phase == .codeStage { return codeStage?.model }
        return PhoneEnrollmentModel(
            isSending: state.phase == .sending, problem: state.problem, requestError: state.requestError,
            canSwitch: host?.canSwitch ?? false,
            submit: MfaAction<String> { [weak self] in self?.send(.submit($0)) },
            switchFactor: MfaAction<Void> { [weak self] in self?.host?.switchFactor() },
            cancel: MfaAction<Void> { [weak self] in self?.host?.cancel() })
    }

    func start() { host?.modelDidChange() }

    func deactivate() {
        send(.deactivate)
        codeStage?.deactivate()
    }

    func appBecameActive() { codeStage?.appBecameActive() }
    func appBecameInactive() { codeStage?.appBecameInactive() }

    func cancelAndWait() async {
        isStopped = true
        await inFlight?.value
        await codeStage?.cancelAndWait()
    }

    private func send(_ event: PhoneEnrollmentEvent) {
        guard !isStopped else { return }
        let (next, effects) = PhoneEnrollmentMachine.reduce(state, event)
        state = next
        effects.forEach(run)
        host?.modelDidChange()
    }

    private func run(_ effect: PhoneEnrollmentEffect) {
        switch effect {
        case let .send(number, epoch):
            request(epoch) { session in
                switch try await session.transport.sendCode(to: number, while: { session.isWanted(epoch) }) {
                case let .sent(canResend): return .sent(canResend: canResend, epoch: epoch)
                case let .rejected(problem): return .rejected(problem, epoch: epoch)
                }
            }
        case let .startCode(number, canResend):
            guard let host else { return }
            let stage = PhoneEnrollmentCodeStage(number: number, canResend: canResend, transport: transport,
                                                 policy: policy, clock: clock, host: host, factor: factor)
            codeStage = stage
            stage.start()
        case let .fail(error):
            host?.failed(error)
        }
    }

    private func isWanted(_ epoch: Int) -> Bool { !isStopped && state.isActive && state.epoch == epoch }

    /// One request at a time. Cancelling a Task doesn't cancel its HTTP call, so the flow waits for the last one.
    private func request(_ epoch: Int, call: @escaping (PhoneEnrollmentSession) async throws -> PhoneEnrollmentEvent) {
        let previous = inFlight
        inFlight = Task { [weak self] in
            await previous?.value
            guard let self, self.isWanted(epoch) else { return }
            do {
                self.send(try await call(self))
            } catch is CancellationError {
                return                                       // the user left while it waited for its turn
            } catch {
                self.send(.failed(.from(error), epoch: epoch))
            }
        }
    }
}
