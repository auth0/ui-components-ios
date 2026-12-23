import Foundation

/// Which of the set-up's three sheets is up once the key is here, in the design's order: the QR code, the key for
/// typing it in (reached from the QR code, and back), and the first code.
enum TotpEnrollmentStep: Equatable {
    case scan, key, code
}

struct TotpEnrollmentState: Equatable {
    enum Phase: Equatable { case idle, starting, showing, confirming, finished }

    var phase = Phase.idle
    /// The sheet that shows. It starts on the QR code, and stays where it is while a request runs.
    var step = TotpEnrollmentStep.scan
    /// What the user scans or types into their app. Set from `.showing` on.
    var key: TotpEnrollmentKey?
    /// The last code was wrong. Cleared when another code is submitted.
    var isCodeRejected = false
    /// The last request never reached the server (`.network`). Cleared when the next one starts.
    var requestError: MfaError?
    /// The key could not be fetched because the connection dropped: the sheet stays, with Try again.
    var startFailed = false
    /// False once the user moved to another factor: no new requests.
    var isActive = true

    /// A request is running: the sheet is locked.
    var isBusy: Bool { phase == .starting || phase == .confirming }
    /// There is nothing to draw yet (no key, and no failed ask to explain), so the Core's loading screen stands in.
    var isWaitingForFirstKey: Bool { key == nil && !startFailed }
    /// Going back to the list is allowed unless a request is running: its answer must land on the screen it left from.
    var canLeave: Bool { !isBusy }
}

enum TotpEnrollmentEvent: Equatable {
    /// Ask for the key: the first time, or Try again after a lost connection.
    case begin
    case started(TotpEnrollmentKey)
    case startFailed(MfaError)
    /// "Can't scan the QR code?": the key to type in.
    case showKey
    /// "Scan the QR code instead".
    case showScan
    /// Continue on the QR code or the key: on to the code.
    case proceed
    case submit(code: String)
    case confirmed(TotpEnrollmentConfirmation)
    case confirmFailed(MfaError)
    case deactivate
}

enum TotpEnrollmentReport: Equatable {
    case completed
    case anotherFactor([MfaFactorOffer])
    case failed(MfaError)
}

enum TotpEnrollmentEffect: Equatable {
    case requestKey
    case confirm(code: String)
    case report(TotpEnrollmentReport)
}

/// Every decision of the authenticator app set-up. Pure: no UI, no network, no clock.
enum TotpEnrollmentMachine {
    /// How many digits an authenticator app's code has.
    static let codeLength = 6

    static func reduce(_ old: TotpEnrollmentState, _ event: TotpEnrollmentEvent)
        -> (TotpEnrollmentState, [TotpEnrollmentEffect]) {
        var state = old
        let effects = state.apply(event)
        return (state, effects)
    }
}

extension TotpEnrollmentState {
    // swiftlint:disable:next cyclomatic_complexity function_body_length
    fileprivate mutating func apply(_ event: TotpEnrollmentEvent) -> [TotpEnrollmentEffect] {
        switch event {
        case .begin:
            // Not while a request runs or a key is showing.
            guard isActive, phase == .idle else { return [] }
            phase = .starting
            requestError = nil
            return [.requestKey]
        case let .started(key):
            guard phase == .starting, isActive else { return [] }
            self.key = key
            startFailed = false
            phase = .showing
            return []
        case let .startFailed(error):
            guard phase == .starting else { return [] }
            guard error == .network else { return finish(.failed(error)) }
            phase = .idle
            startFailed = true
            requestError = error
            return []
        case .showKey:
            // Only where there is a key to type: a link without a secret has none.
            guard phase == .showing, isActive, step == .scan, key?.secret != nil else { return [] }
            step = .key
            return []
        case .showScan:
            guard phase == .showing, isActive, step == .key else { return [] }
            step = .scan
            return []
        case .proceed:
            guard phase == .showing, isActive, step != .code else { return [] }
            step = .code
            return []
        case let .submit(code):
            // Continue is off on the sheet until the code is complete; this holds a replaced sheet to the same, keeps
            // one check at a time, and never sends what Auth0.swift would refuse (and end the sign-in over).
            guard phase == .showing, step == .code, isActive, code.count == TotpEnrollmentMachine.codeLength,
                  code.allSatisfy({ $0.isASCII && $0.isNumber }) else { return [] }
            phase = .confirming
            isCodeRejected = false
            requestError = nil
            return [.confirm(code: code)]
        case let .confirmed(answer):
            guard phase == .confirming else { return [] }
            switch answer {
            case .verified:
                // Counts even after the user moved on: the server has moved on.
                return finish(.completed)
            case let .anotherFactor(offers):
                return finish(.anotherFactor(offers))
            case .rejected:
                phase = .showing
                isCodeRejected = true
                return []
            }
        case let .confirmFailed(error):
            guard phase == .confirming else { return [] }
            // A dropped connection leaves the key and the app's code as they are; anything else, including too many
            // wrong codes (the server locked the challenge), ends the factor.
            guard error == .network else { return finish(.failed(error)) }
            phase = .showing
            requestError = error
            return []
        case .deactivate:
            isActive = false
            return []
        }
    }

    private mutating func finish(_ report: TotpEnrollmentReport) -> [TotpEnrollmentEffect] {
        phase = .finished
        return [.report(report)]
    }
}
