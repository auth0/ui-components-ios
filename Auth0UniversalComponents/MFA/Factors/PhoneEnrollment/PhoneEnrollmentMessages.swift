import Foundation

/// The copy for setting up a phone: the row in the list, the sheet that asks for the number, and the sheet that takes
/// the code. Reach it through `MfaMessages.phoneEnrollment`.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct PhoneEnrollmentMessages: MfaFactorMessages {
    /// The row in the list of ways to set up.
    public var row = MfaHeaderMessage(titleKey: "mfa.phoneEnrollment.row.title",
                                      descriptionKey: "mfa.phoneEnrollment.row.description")
    /// The word at the end of the row, where other lists have a chevron.
    @Auth0Word("mfa.phoneEnrollment.row.action") public var rowAction: String

    /// The sheet that asks for the number.
    public struct NumberSheet: Sendable {
        /// The first line of text.
        @Auth0Word("mfa.phoneEnrollment.number.title") public var title: String
        /// The line under the title.
        @Auth0Word("mfa.phoneEnrollment.number.subtitle") public var subtitle: String
        /// What VoiceOver says for the close button.
        @Auth0Word("mfa.phoneEnrollment.close") public var close: String
        /// The button that sends the code.
        @Auth0Word("mfa.phoneEnrollment.number.send") public var send: String
        /// Under the field when the number can't be used.
        @Auth0Word("mfa.phoneEnrollment.number.invalidNumber") public var invalidNumber: String
        /// Under the field when too many messages were sent.
        @Auth0Word("mfa.phoneEnrollment.number.tooManyRequests") public var tooManyRequests: String
        /// Under the field when the connection dropped. The number is still good.
        @Auth0Word("mfa.phoneEnrollment.number.noConnection") public var noConnection: String

        /// Creates the default words.
        public init() {}
    }

    /// The sheet that takes the code.
    public struct CodeSheet: Sendable {
        /// The first line of text. The closure receives how many digits the code has.
        public var title: @Sendable (_ digits: Int) -> String = { digits in
            Auth0Strings.current("mfa.phoneEnrollment.code.title", digits)
        }
        /// The line under the title. The closure receives the number the code was sent to.
        public var subtitle: @Sendable (_ number: String) -> String = { number in
            Auth0Strings.current("mfa.phoneEnrollment.code.subtitle", number)
        }
        /// The label above the code boxes.
        @Auth0Word("mfa.phoneEnrollment.code.fieldLabel") public var fieldLabel: String
        /// The button that checks the code.
        @Auth0Word("mfa.phoneEnrollment.code.verify") public var verify: String
        /// Under the boxes when the code was wrong.
        @Auth0Word("mfa.phoneEnrollment.code.invalidCode") public var invalidCode: String
        /// Under the boxes when the code timed out.
        @Auth0Word("mfa.phoneEnrollment.code.expiredCode") public var expiredCode: String
        /// Under the boxes when the connection dropped. The code on the phone still works.
        @Auth0Word("mfa.phoneEnrollment.code.noConnection") public var noConnection: String
        /// Under the boxes when a new code was refused because too many were asked for.
        @Auth0Word("mfa.phoneEnrollment.code.tooManyRequests") public var tooManyRequests: String
        /// The resend button's title when it can be used.
        @Auth0Word("mfa.phoneEnrollment.code.resend") public var resend: String
        /// The resend button's title while it counts down. The closure receives the seconds left.
        public var resendCooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            Auth0Strings.current("mfa.phoneEnrollment.code.resendCooldown", seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// The number sheet.
    public var number = NumberSheet()
    /// The code sheet.
    public var code = CodeSheet()

    /// Creates the default words.
    public init() {}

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
