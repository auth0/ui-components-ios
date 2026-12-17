import Foundation

private func text(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
    String(localized: key, defaultValue: defaultValue, bundle: ResourceBundle.default)
}

/// The copy for setting up a phone: the row in the list, the sheet that asks for the number, and the sheet that takes
/// the code. Reach it through `MfaMessages.phoneEnrollment`.
public struct PhoneEnrollmentMessages: MfaFactorMessages {
    /// The row in the list of ways to set up.
    public var row = MfaHeaderMessage(title: text("mfa.phoneEnrollment.row.title", "Phone"),
                                      description: text("mfa.phoneEnrollment.row.description",
                                                        "Get a code by text message"))
    /// The word at the end of the row, where other lists have a chevron.
    public var rowAction = text("mfa.phoneEnrollment.row.action", "Set up")

    /// The sheet that asks for the number.
    public struct NumberSheet: Sendable {
        /// The first line of text.
        public var title = text("mfa.phoneEnrollment.number.title", "Enter your phone number")
        /// The line under the title.
        public var subtitle = text("mfa.phoneEnrollment.number.subtitle",
                                   "We will send you a verification code through SMS.")
        /// What VoiceOver says for the close button.
        public var close = text("mfa.phoneEnrollment.close", "Close")
        /// The button that sends the code.
        public var send = text("mfa.phoneEnrollment.number.send", "Continue")
        /// Under the field when the number can't be used.
        public var invalidNumber = text("mfa.phoneEnrollment.number.invalidNumber", "Enter a valid phone number.")
        /// Under the field when too many messages were sent.
        public var tooManyRequests = text("mfa.phoneEnrollment.number.tooManyRequests",
                                          "Too many messages were sent. Please try again later.")
        /// Under the field when the connection dropped. The number is still good.
        public var noConnection = text("mfa.phoneEnrollment.number.noConnection",
                                       "No connection. Check your connection and try again.")
    }

    /// The sheet that takes the code.
    public struct CodeSheet: Sendable {
        /// The first line of text. The closure receives how many digits the code has.
        public var title: @Sendable (_ digits: Int) -> String = { digits in
            String(localized: "mfa.phoneEnrollment.code.title", defaultValue: "Enter the \(digits)-digit code",
                   bundle: ResourceBundle.default)
        }
        /// The line under the title. The closure receives the number the code was sent to.
        public var subtitle: @Sendable (_ number: String) -> String = { number in
            String(localized: "mfa.phoneEnrollment.code.subtitle", defaultValue: "We sent a code to \(number).",
                   bundle: ResourceBundle.default)
        }
        /// The label above the code boxes.
        public var fieldLabel = text("mfa.phoneEnrollment.code.fieldLabel", "Verification code")
        /// The button that checks the code.
        public var verify = text("mfa.phoneEnrollment.code.verify", "Verify")
        /// Under the boxes when the code was wrong.
        public var invalidCode = text("mfa.phoneEnrollment.code.invalidCode",
                                      "That code isn't right. Check the message and try again.")
        /// Under the boxes when the code timed out.
        public var expiredCode = text("mfa.phoneEnrollment.code.expiredCode",
                                      "This code has expired. Send a new one and try again.")
        /// Under the boxes when the connection dropped. The code on the phone still works.
        public var noConnection = text("mfa.phoneEnrollment.code.noConnection",
                                       "No connection. Check your connection and try again.")
        /// Under the boxes when a new code was refused because too many were asked for.
        public var tooManyRequests = text("mfa.phoneEnrollment.code.tooManyRequests",
                                          "Too many codes were requested. Please try again later.")
        /// The resend button's title when it can be used.
        public var resend = text("mfa.phoneEnrollment.code.resend", "Resend code")
        /// The resend button's title while it counts down. The closure receives the seconds left.
        public var resendCooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            String(localized: "mfa.phoneEnrollment.code.resendCooldown", defaultValue: "Resend in \(seconds) sec",
                   bundle: ResourceBundle.default)
        }
    }

    /// The number sheet.
    public var number = NumberSheet()
    /// The code sheet.
    public var code = CodeSheet()

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "phoneEnrollment"
    /// The default words.
    public static var defaults: PhoneEnrollmentMessages { PhoneEnrollmentMessages() }
}

extension MfaMessages {
    /// `$0.phoneEnrollment.number.title = "…"`
    public var phoneEnrollment: PhoneEnrollmentMessages {
        get { self[PhoneEnrollmentMessages.self] }
        set { self[PhoneEnrollmentMessages.self] = newValue }
    }
}
