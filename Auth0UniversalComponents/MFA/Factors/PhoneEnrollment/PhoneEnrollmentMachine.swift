import Foundation

/// Where setting up a phone is, up to the code step.
struct PhoneEnrollmentState: Equatable {
    /// `choosingWay` comes between the number and the send, and only when the server listed more than one way.
    enum Phase: Equatable { case entering, choosingWay, sending, codeStage, finished }

    var phase = Phase.entering
    /// Bumped on every send, so an answer about a number the user has since replaced can be recognised and dropped.
    var epoch = 0
    /// The number last accepted, in international format. It is kept while the user is on the way step, so Edit shows
    /// it again, and while a send is retried.
    var number: String?
    /// What the offer listed, in the order to show. Fixed for the life of the flow.
    let ways: [PhoneEnrollmentWay]
    /// How the code goes: what the user chose, or the only way there is. It starts as `PhoneEnrollmentWayRule.initial`,
    /// and a user who comes back with Edit finds their last choice still there.
    var way: PhoneEnrollmentWay
    /// Why the last send was refused, shown on the step the send came from. Cleared when the next request starts.
    var problem: PhoneEnrollmentProblem?
    /// The last send failed before the server answered (a lost connection). Cleared when the next request starts.
    var requestError: MfaError?
    /// `false` once the sheet was left: nothing more is accepted, and no answer starts a code step.
    var isActive = true

    init(ways: [PhoneEnrollmentWay] = [.text]) {
        self.ways = ways
        way = PhoneEnrollmentWayRule.initial(ways)
    }

    /// Whether the user chooses how the code goes. When not, the way step never shows: a number is sent as it is given.
    var asksForWay: Bool { PhoneEnrollmentWayRule.asks(ways) }
}

enum PhoneEnrollmentEvent: Equatable {
    /// A number was typed. It is checked here; then the way step opens, or (with one way) the code is sent.
    case submit(String)
    /// Continue on the way step: the code is sent this way.
    case chooseWay(PhoneEnrollmentWay)
    /// Back from the way step to the number step, the number kept.
    case editNumber
    /// The server sent the code. `epoch` says which send this answers.
    case sent(canResend: Bool, epoch: Int)
    /// The server won't send to this number now.
    case rejected(PhoneEnrollmentProblem, epoch: Int)
    /// The send failed with no answer to act on: a lost connection can be retried, anything else ends the flow.
    case failed(MfaError, epoch: Int)
    /// The sheet was left.
    case deactivate
}

enum PhoneEnrollmentEffect: Equatable {
    /// Send a code to `number`, by `way`. `epoch` comes back with the answer.
    case send(number: String, way: PhoneEnrollmentWay, epoch: Int)
    /// A code is on the phone: hand over to the step that takes it.
    case startCode(number: String, way: PhoneEnrollmentWay, canResend: Bool)
    /// End the flow with this error.
    case fail(MfaError)
}

/// Every decision of setting up a phone, up to the code step: the number, how the code goes, and the send. Pure: no UI,
/// no network, no clock.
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

extension PhoneEnrollmentState {
    fileprivate mutating func apply(_ event: PhoneEnrollmentEvent) -> [PhoneEnrollmentEffect] {
        switch event {
        case let .submit(raw): return submit(raw)
        case let .chooseWay(way): return chooseWay(way)
        case .editNumber: return editNumber()
        case let .sent(canResend, epoch): return sent(canResend: canResend, epoch: epoch)
        case let .rejected(reason, epoch): return rejected(reason, epoch: epoch)
        case let .failed(error, epoch): return failed(error, epoch: epoch)
        case .deactivate:
            isActive = false
            return []
        }
    }

    /// Only from the number step. A number that can't work is refused here and never sent.
    private mutating func submit(_ raw: String) -> [PhoneEnrollmentEffect] {
        guard phase == .entering, isActive else { return [] }
        requestError = nil
        guard let number = PhoneEnrollmentMachine.normalized(raw) else {
            problem = .invalidNumber                    // refused here: a number that can't work is never sent
            return []
        }
        problem = nil
        self.number = number
        guard !asksForWay else {
            phase = .choosingWay                        // nothing is sent until the user says how
            return []
        }
        return beginSending(to: number)
    }

    /// Only from the way step. The choice is remembered, so Edit and a retry find it again.
    private mutating func chooseWay(_ chosen: PhoneEnrollmentWay) -> [PhoneEnrollmentEffect] {
        guard phase == .choosingWay, isActive, let number else { return [] }
        requestError = nil
        problem = nil
        way = chosen
        return beginSending(to: number)
    }

    /// Only from the way step: back to the number, with nothing sent.
    private mutating func editNumber() -> [PhoneEnrollmentEffect] {
        guard phase == .choosingWay, isActive else { return [] }
        requestError = nil
        problem = nil
        phase = .entering                               // the number is kept: the step shows it again
        return []
    }

    /// One place that sends, for both ways in (a number with no choice to make, and a choice).
    private mutating func beginSending(to number: String) -> [PhoneEnrollmentEffect] {
        epoch += 1
        phase = .sending
        return [.send(number: number, way: way, epoch: epoch)]
    }

    private mutating func sent(canResend: Bool, epoch: Int) -> [PhoneEnrollmentEffect] {
        // Not after the screen was left: a code step started now would have nothing to end it.
        guard phase == .sending, epoch == self.epoch, isActive, let number else { return [] }
        phase = .codeStage
        return [.startCode(number: number, way: way, canResend: canResend)]
    }

    private mutating func rejected(_ reason: PhoneEnrollmentProblem, epoch: Int) -> [PhoneEnrollmentEffect] {
        guard phase == .sending, epoch == self.epoch else { return [] }
        problem = reason
        // A limit says nothing against the number: the user can try again later or change it, from the step they
        // chose on. A refused number is what is wrong, so it goes back to where it is typed.
        phase = reason == .tooManyRequests && asksForWay ? .choosingWay : .entering
        return []
    }

    private mutating func failed(_ error: MfaError, epoch: Int) -> [PhoneEnrollmentEffect] {
        guard phase == .sending, epoch == self.epoch else { return [] }
        switch error {
        case .network:
            // The number and the way are still good: the step the send came from can be retried.
            phase = asksForWay ? .choosingWay : .entering
            requestError = .network
            return []
        default:
            phase = .finished
            return [.fail(error)]
        }
    }
}
