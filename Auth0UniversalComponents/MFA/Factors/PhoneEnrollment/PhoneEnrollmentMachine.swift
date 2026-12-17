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

    /// A number in international format: a plus, then 7 to 15 digits, the first not 0. What a paste carries besides
    /// that is dropped first: spaces of any kind (a non-breaking one too), the invisible direction marks some apps add
    /// around a number, every dash (a non-breaking hyphen too), and the usual brackets and dots. A trailing newline
    /// goes with the whitespace. Letters and any other sign are refused, never dropped.
    static func normalized(_ raw: String) -> String? {
        var kept = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars where !isSeparator(scalar) { kept.append(scalar) }
        guard kept.first == "+" else { return nil }
        let digits = kept.dropFirst()
        guard (7...15).contains(digits.count), digits.first != "0",
              digits.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }) else { return nil }
        return String(kept)
    }

    private static func isSeparator(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.properties.isWhitespace || "()-.".unicodeScalars.contains(scalar) { return true }
        switch scalar.properties.generalCategory {
        case .format, .dashPunctuation: return true
        default: return false
        }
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
