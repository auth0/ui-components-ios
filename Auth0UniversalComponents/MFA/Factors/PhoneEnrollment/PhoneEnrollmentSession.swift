import Foundation

/// Runs the setting up of a phone, from "which number" to "verified": the number step, the step that asks how the code
/// goes (only when the server listed more than one way), then the code step. It owns everything about all of them; the
/// Core only hears the result.
@MainActor
final class PhoneEnrollmentSession: MfaFactorSession {
    private var state: PhoneEnrollmentState
    private let factor: MfaFactorID
    private let transport: PhoneEnrollmentTransport
    private let policy: PhoneEnrollmentPolicy
    private let clock: MfaClock
    /// Shared by every session of this factor: the wait after a code went to a number outlives the sheet.
    private let ledger: PhoneEnrollmentSendLedger
    private weak var host: MfaFactorHost?
    private var codeStage: PhoneEnrollmentCodeStage?
    private var inFlight: Task<Void, Never>?
    /// Set when the flow is over: nothing more is reported or sent.
    private var isStopped = false

    /// `ways` are the ways the offer listed (see ``PhoneEnrollmentWay/listed(in:)``).
    init(factor: MfaFactorID, transport: PhoneEnrollmentTransport, policy: PhoneEnrollmentPolicy, clock: MfaClock,
         host: MfaFactorHost, ledger: PhoneEnrollmentSendLedger? = nil, ways: [PhoneEnrollmentWay] = [.text]) {
        state = PhoneEnrollmentState(ways: ways)
        self.factor = factor
        self.transport = transport
        self.policy = policy
        self.clock = clock
        self.ledger = ledger ?? PhoneEnrollmentSendLedger()
        self.host = host
    }

    /// The step that is up: the code step once a code went out; the way step while the user chooses, and while the send
    /// that follows runs (the progress stays on its Continue button); the number step for everything else.
    var model: (any MfaFactorModel)? {
        switch state.phase {
        case .codeStage: return codeStage?.model
        case .choosingWay: return wayModel
        // The send that follows a choice stays on the step that asked, with the progress on its button.
        case .sending where state.asksForWay: return wayModel
        case .entering, .sending, .finished: return numberModel
        }
    }

    /// Carries the number last given and the ways on offer, so a number step reached with Edit shows the number and
    /// words itself for what the server can do.
    private var numberModel: PhoneEnrollmentModel {
        PhoneEnrollmentModel(
            isSending: state.phase == .sending, problem: state.problem, requestError: state.requestError,
            canSwitch: host?.canSwitch ?? false,
            submit: MfaAction<String> { [weak self] in self?.send(.submit($0)) },
            switchFactor: MfaAction<Void> { [weak self] in self?.host?.switchFactor() },
            cancel: MfaAction<Void> { [weak self] in self?.host?.cancel() },
            number: state.number ?? "", ways: state.ways)
    }

    /// `initial` is the way chosen last, so the choice survives going back to the number and forward again.
    private var wayModel: PhoneEnrollmentWayModel {
        PhoneEnrollmentWayModel(
            ways: state.ways, initial: state.way, number: state.number ?? "", isSending: state.phase == .sending,
            problem: state.problem, requestError: state.requestError, canSwitch: host?.canSwitch ?? false,
            submit: MfaAction<PhoneEnrollmentWay> { [weak self] in self?.send(.chooseWay($0)) },
            edit: MfaAction<Void> { [weak self] in self?.send(.editNumber) },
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
        case let .send(number, way, epoch):
            // A code went to this number a moment ago (the sheet was closed and opened again): nothing is sent. A
            // second text or call now would skip the wait, whichever way it goes. The wait is kept per number, so
            // correcting a typo isn't held back.
            if ledger.isWaiting(for: number, cooldownSeconds: policy.resendCooldownSeconds) {
                send(.rejected(.tooManyRequests, epoch: epoch))
                return
            }
            request(epoch) { session in
                switch try await session.transport.sendCode(to: number, via: way,
                                                            while: { session.isWanted(epoch) }) {
                case let .sent(canResend):
                    session.ledger.sent(number, canResend: canResend)
                    return .sent(canResend: canResend, epoch: epoch)
                case let .rejected(problem): return .rejected(problem, epoch: epoch)
                }
            }
        case let .startCode(number, way, canResend):
            guard let host else { return }
            let stage = PhoneEnrollmentCodeStage(number: number, way: way, canResend: canResend, transport: transport,
                                                 policy: policy, clock: clock, host: host, factor: factor,
                                                 ledger: ledger)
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
