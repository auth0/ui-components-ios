import Foundation

struct PhoneEnrollmentState: Equatable {
    enum Phase: Equatable { case entering, sending, codeStage, finished }

    var phase = Phase.entering
    /// Bumped on every send, so an answer about a number the user has since replaced can be recognised and dropped.
    var epoch = 0
    var number: String?
    var problem: PhoneEnrollmentProblem?
    var requestError: MfaError?
    var isActive = true
}

enum PhoneEnrollmentEvent: Equatable {
    case submit(String)
    case sent(canResend: Bool, epoch: Int)
    case rejected(PhoneEnrollmentProblem, epoch: Int)
    case failed(MfaError, epoch: Int)
    case deactivate
}

enum PhoneEnrollmentEffect: Equatable {
    case send(number: String, epoch: Int)
    /// A code is on the phone: hand over to the step that takes it.
    case startCode(number: String, canResend: Bool)
    case fail(MfaError)
}

/// Every decision of the number step. Pure: no UI, no network, no clock.
enum PhoneEnrollmentMachine {
    static func reduce(_ old: PhoneEnrollmentState, _ event: PhoneEnrollmentEvent)
        -> (PhoneEnrollmentState, [PhoneEnrollmentEffect]) {
        var state = old
        let effects = state.apply(event)
        return (state, effects)
    }

    /// A number in international format: a plus, then 7 to 15 digits, the first not 0. Spaces and the usual
    /// separators are dropped first.
    static func normalized(_ raw: String) -> String? {
        let kept = raw.filter { !" ()-.".contains($0) }
        guard kept.range(of: #"^\+[1-9][0-9]{6,14}$"#, options: .regularExpression) != nil else { return nil }
        return kept
    }
}

// swiftlint:disable cyclomatic_complexity

extension PhoneEnrollmentState {
    fileprivate mutating func apply(_ event: PhoneEnrollmentEvent) -> [PhoneEnrollmentEffect] {
        switch event {
        case let .submit(raw):
            guard phase == .entering, isActive else { return [] }
            requestError = nil
            guard let number = PhoneEnrollmentMachine.normalized(raw) else {
                problem = .invalidNumber                // refused here: a number that can't work is never sent
                return []
            }
            epoch += 1
            phase = .sending
            problem = nil
            self.number = number
            return [.send(number: number, epoch: epoch)]
        case let .sent(canResend, epoch):
            // Not after the screen was left: a code step started now would have nothing to end it.
            guard phase == .sending, epoch == self.epoch, isActive, let number else { return [] }
            phase = .codeStage
            return [.startCode(number: number, canResend: canResend)]
        case let .rejected(reason, epoch):
            guard phase == .sending, epoch == self.epoch else { return [] }
            phase = .entering
            problem = reason
            return []
        case let .failed(error, epoch):
            guard phase == .sending, epoch == self.epoch else { return [] }
            switch error {
            case .network:
                phase = .entering                        // the number is still good: the same step can be retried
                requestError = .network
                return []
            default:
                phase = .finished
                return [.fail(error)]
            }
        case .deactivate:
            isActive = false
            return []
        }
    }
}

// swiftlint:enable cyclomatic_complexity
