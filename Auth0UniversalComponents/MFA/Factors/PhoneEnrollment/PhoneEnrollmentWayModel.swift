import Foundation

/// How the code reaches the phone being set up. The server lists the ones it can use; the user is asked only when it
/// lists both (see ``PhoneEnrollmentWayModel``). The raw value is what an offer carries between the layers.
public enum PhoneEnrollmentWay: String, Sendable, CaseIterable {
    /// A text message.
    case text
    /// A phone call that reads the code out.
    case voice
}

/// The step where the user chooses how the code reaches their phone: a text message or a call. It is shown only when
/// the server lists both (see `PhoneEnrollmentWayRule`), after the number and before anything is sent.
public struct PhoneEnrollmentWayModel: MfaFactorModel, Equatable {
    /// The ways to choose from, in the order to show them. Two or more.
    public let ways: [PhoneEnrollmentWay]
    /// The way that is selected when the step opens: the last one chosen, or the first choice at the start.
    public let initial: PhoneEnrollmentWay
    /// The number the code will go to, in international format (`+15551230000`). Show it with "Edit".
    public let number: String
    /// The code is being sent: show progress on the button and don't take another.
    public let isSending: Bool
    /// The server won't send to this number for now: ``PhoneEnrollmentProblem/tooManyRequests``. The user can try
    /// again later, or change the number with ``edit``. Show `messages.phoneEnrollment.way.tooManyRequests`. `nil`
    /// otherwise; cleared when the next request starts or the user goes back to the number.
    public let problem: PhoneEnrollmentProblem?
    /// The last request failed before the server answered: `.network` when the connection dropped. The choice is still
    /// good, so send again. `nil` otherwise; cleared when the next request starts.
    public let requestError: MfaError?
    /// Whether there is a list to go back to.
    public let canSwitch: Bool
    /// Sends the code the way the user chose.
    public let submit: MfaAction<PhoneEnrollmentWay>
    /// Goes back to the number step, with the number kept.
    public let edit: MfaAction<Void>
    /// Goes back to the list.
    public let switchFactor: MfaAction<Void>
    /// Ends the flow as cancelled.
    public let cancel: MfaAction<Void>

    /// Creates a model.
    public init(ways: [PhoneEnrollmentWay] = [.text, .voice], initial: PhoneEnrollmentWay = .text,
                number: String = "", isSending: Bool = false, problem: PhoneEnrollmentProblem? = nil,
                requestError: MfaError? = nil, canSwitch: Bool = true,
                submit: MfaAction<PhoneEnrollmentWay> = .init { _ in }, edit: MfaAction<Void> = .none,
                switchFactor: MfaAction<Void> = .none, cancel: MfaAction<Void> = .none) {
        self.ways = ways
        self.initial = initial
        self.number = number
        self.isSending = isSending
        self.problem = problem
        self.requestError = requestError
        self.canSwitch = canSwitch
        self.submit = submit
        self.edit = edit
        self.switchFactor = switchFactor
        self.cancel = cancel
    }
}
