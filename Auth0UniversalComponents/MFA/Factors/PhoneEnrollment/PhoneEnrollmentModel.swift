import Foundation

/// The step where the user gives the phone number a code should be sent to.
public struct PhoneEnrollmentModel: MfaFactorModel, Equatable {
    /// The number last submitted, in international format, or empty before the first. A screen that comes back here
    /// (after "Edit" on the step that asks how to get the code) shows it again instead of an empty field.
    public let number: String
    /// The ways the server can reach this phone, so the words can say "text", "call" or both. At least one; a text
    /// when the server listed nothing this version knows.
    public let ways: [PhoneEnrollmentWay]
    /// The number was submitted and the code is being sent: show progress on the button and don't take another.
    public let isSending: Bool
    /// The server refused the number. Cleared when another is submitted. Show
    /// `messages.phoneEnrollment.number.invalidNumber` or `.number.tooManyRequests`.
    public let problem: PhoneEnrollmentProblem?
    /// The last request failed before the server answered: `.network` when the connection dropped. The number is still
    /// valid, so submit it again. `nil` otherwise; cleared when the next request starts.
    public let requestError: MfaError?
    /// Whether there is a list to go back to.
    public let canSwitch: Bool
    /// Sends a code. Pass the whole number in international format (`+15551230000`); anything else is refused with
    /// ``PhoneEnrollmentProblem/invalidNumber`` without a request.
    public let submit: MfaAction<String>
    /// Goes back to the list.
    public let switchFactor: MfaAction<Void>
    /// Ends the flow as cancelled.
    public let cancel: MfaAction<Void>

    /// Creates a model.
    public init(isSending: Bool = false, problem: PhoneEnrollmentProblem? = nil, requestError: MfaError? = nil,
                canSwitch: Bool = true, submit: MfaAction<String> = .init { _ in },
                switchFactor: MfaAction<Void> = .none, cancel: MfaAction<Void> = .none,
                number: String = "", ways: [PhoneEnrollmentWay] = [.text]) {
        self.number = number
        self.ways = ways
        self.isSending = isSending
        self.problem = problem
        self.requestError = requestError
        self.canSwitch = canSwitch
        self.submit = submit
        self.switchFactor = switchFactor
        self.cancel = cancel
    }
}

extension MfaFactorID {
    /// Set up a phone for texted or called codes, at the end of sign-up.
    public static let phoneEnrollment: MfaFactorID = "phoneEnrollment"
}
