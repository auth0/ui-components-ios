import Foundation

/// The copy for setting up a phone: the row in the list, the sheet that asks for the number, and the sheet that takes
/// the code. Reach it through `MfaMessages.phoneEnrollment`.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct PhoneEnrollmentMessages: MfaFactorMessages {
    /// The row in the list of ways to set up.
    public var row = MfaHeaderMessage(title: .mfa.phoneEnrollment.row.title,
        description: .mfa.phoneEnrollment.row.description)
    /// The word at the end of the row, where other lists have a chevron.
    public var rowAction: Auth0Text = .mfa.phoneEnrollment.row.action

    /// The sheet that asks for the number.
    public struct NumberSheet: Sendable {
        /// The first line of text.
        public var title: Auth0Text = .mfa.phoneEnrollment.number.title
        /// The line under the title.
        public var subtitle: Auth0Text = .mfa.phoneEnrollment.number.subtitle
        /// What VoiceOver says for the close button.
        public var close: Auth0Text = .mfa.phoneEnrollment.close
        /// The button that sends the code.
        public var send: Auth0Text = .mfa.phoneEnrollment.number.send
        /// Under the field when the number can't be used.
        public var invalidNumber: Auth0Text = .mfa.phoneEnrollment.number.invalidNumber
        /// Under the field when too many messages were sent.
        public var tooManyRequests: Auth0Text = .mfa.phoneEnrollment.number.tooManyRequests
        /// Under the field when the connection dropped. The number is still good.
        public var noConnection: Auth0Text = .mfa.phoneEnrollment.number.noConnection

        /// Creates the default words.
        public init() {}
    }

    /// The sheet that takes the code.
    public struct CodeSheet: Sendable {
        /// The first line of text. The closure receives how many digits the code has.
        public var title: @Sendable (_ digits: Int) -> Auth0Text = { digits in
            Auth0Text.mfa.phoneEnrollment.code.title(digits)
        }
        /// The line under the title. The closure receives the number the code was sent to.
        public var subtitle: @Sendable (_ number: String) -> Auth0Text = { number in
            Auth0Text.mfa.phoneEnrollment.code.subtitle(number)
        }
        /// The label above the code boxes.
        public var fieldLabel: Auth0Text = .mfa.phoneEnrollment.code.fieldLabel
        /// The button that checks the code.
        public var verify: Auth0Text = .mfa.phoneEnrollment.code.verify
        /// Under the boxes when the code was wrong.
        public var invalidCode: Auth0Text = .mfa.phoneEnrollment.code.invalidCode
        /// Under the boxes when the code timed out.
        public var expiredCode: Auth0Text = .mfa.phoneEnrollment.code.expiredCode
        /// Under the boxes when the connection dropped. The code on the phone still works.
        public var noConnection: Auth0Text = .mfa.phoneEnrollment.code.noConnection
        /// Under the boxes when a new code was refused because too many were asked for.
        public var tooManyRequests: Auth0Text = .mfa.phoneEnrollment.code.tooManyRequests
        /// The resend button's title when it can be used.
        public var resend: Auth0Text = .mfa.phoneEnrollment.code.resend
        /// The resend button's title while it counts down. The closure receives the seconds left.
        public var resendCooldown: @Sendable (_ seconds: Int) -> Auth0Text = { seconds in
            Auth0Text.mfa.phoneEnrollment.code.resendCooldown(seconds)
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
