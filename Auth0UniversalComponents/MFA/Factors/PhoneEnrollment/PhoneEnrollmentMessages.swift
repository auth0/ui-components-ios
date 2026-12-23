import Foundation

private func text(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
    String(localized: key, defaultValue: defaultValue, bundle: ResourceBundle.default)
}

/// The copy for setting up a phone: the row in the list, the sheet that asks for the number, the sheet that asks how to
/// get the code (a text message or a call), and the sheet that takes the code. What depends on how the code was sent
/// has its own words for a call. Reach it through `MfaMessages.phoneEnrollment`.
public struct PhoneEnrollmentMessages: MfaFactorMessages {
    /// The row in the list of ways to set up.
    public var row = MfaHeaderMessage(title: text("mfa.phoneEnrollment.row.title", "Phone"),
                                      description: text("mfa.phoneEnrollment.row.description",
                                                        "Get a code by text message"))
    /// The line under the row's title when the phone can be reached by a text message or a call. ``row`` says it for
    /// a phone that is texted only.
    public var rowDescriptionTextOrCall = text("mfa.phoneEnrollment.row.descriptionTextOrCall",
                                               "Get a code by text message or call")
    /// The line under the row's title when the phone can only be called.
    public var rowDescriptionCall = text("mfa.phoneEnrollment.row.descriptionCall", "Get a code by phone call")
    /// The word at the end of the row, where other lists have a chevron.
    public var rowAction = text("mfa.phoneEnrollment.row.action", "Set up")

    /// The sheet that asks for the number.
    public struct NumberSheet: Sendable {
        /// The first line of text.
        public var title = text("mfa.phoneEnrollment.number.title", "Enter your phone number")
        /// The line under the title.
        public var subtitle = text("mfa.phoneEnrollment.number.subtitle",
                                   "We will send you a verification code through SMS.")
        /// The line under the title when the phone can be reached by a text message or a call.
        public var subtitleTextOrCall = text("mfa.phoneEnrollment.number.subtitleTextOrCall",
                                             "We will send you a verification code by text message or call.")
        /// The line under the title when the phone can only be called.
        public var subtitleCall = text("mfa.phoneEnrollment.number.subtitleCall",
                                       "We will call you with a verification code.")
        /// What VoiceOver says for the close button.
        public var close = text("mfa.phoneEnrollment.close", "Close")
        /// The button that sends the code.
        public var send = text("mfa.phoneEnrollment.number.send", "Continue")
        /// Under the field when the number can't be used.
        public var invalidNumber = text("mfa.phoneEnrollment.number.invalidNumber", "Enter a valid phone number.")
        /// Under the field when too many messages were sent.
        public var tooManyRequests = text("mfa.phoneEnrollment.number.tooManyRequests",
                                          "Too many requests. Please try again later.")
        /// Under the field when the connection dropped. The number is still good.
        public var noConnection = text("mfa.phoneEnrollment.number.noConnection",
                                       "No connection. Check your connection and try again.")
    }

    /// The sheet that asks how the code should reach the phone: a text message or a call.
    public struct WaySheet: Sendable {
        /// The first line of text.
        public var title = text("mfa.phoneEnrollment.way.title", "Choose how to get your code")
        /// The line under the title, with "Edit" at its end. The closure receives the number the code goes to.
        public var subtitle: @Sendable (_ number: String) -> String = { number in
            String(localized: "mfa.phoneEnrollment.way.subtitle", defaultValue: "We’ll send a code to \(number)",
                   bundle: ResourceBundle.default)
        }
        /// At the end of the line under the title: goes back to change the number. It is also what VoiceOver says.
        public var edit = text("mfa.phoneEnrollment.way.edit", "Edit")
        /// The question above the choices. It is also what VoiceOver says for the group.
        public var question = text("mfa.phoneEnrollment.way.question", "How do you want to receive the code?")
        /// The choice of a text message.
        public var textMessage = text("mfa.phoneEnrollment.way.text", "Text message")
        /// The choice of a call.
        public var voiceCall = text("mfa.phoneEnrollment.way.voice", "Voice call")
        /// What VoiceOver says for the close button.
        public var close = text("mfa.phoneEnrollment.close", "Close")
        /// The button that sends the code.
        public var send = text("mfa.phoneEnrollment.way.send", "Continue")
        /// Under the choices when the connection dropped. The choice is still good.
        public var noConnection = text("mfa.phoneEnrollment.way.noConnection",
                                       "No connection. Check your connection and try again.")
        /// Under the choices when too many requests were made for this number. It works for a text and a call.
        public var tooManyRequests = text("mfa.phoneEnrollment.way.tooManyRequests",
                                          "Too many requests. Please try again later.")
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
        /// The words for a code that was called.
        public var voice = Voice()
    }

    /// The number sheet.
    public var number = NumberSheet()
    /// The sheet that asks how to get the code.
    public var way = WaySheet()
    /// The code sheet.
    public var code = CodeSheet()

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "phoneEnrollment"
    /// The default words.
    public static var defaults: PhoneEnrollmentMessages { PhoneEnrollmentMessages() }
}

extension PhoneEnrollmentMessages.CodeSheet {
    /// The words that change when the code was read out in a call. The rest of the sheet's words fit both.
    public struct Voice: Sendable {
        /// The line under the title. The closure receives the number that was called.
        public var subtitle: @Sendable (_ number: String) -> String = { number in
            String(localized: "mfa.phoneEnrollment.code.voice.subtitle",
                   defaultValue: "We called \(number) with a code.", bundle: ResourceBundle.default)
        }
        /// Under the boxes when the code was wrong.
        public var invalidCode = text("mfa.phoneEnrollment.code.voice.invalidCode",
                                      "That code isn't right. Check the code you heard and try again.")
        /// Under the boxes when the code timed out.
        public var expiredCode = text("mfa.phoneEnrollment.code.voice.expiredCode",
                                      "This code has expired. Ask for another call and try again.")
        /// The resend button's title when it can be used.
        public var resend = text("mfa.phoneEnrollment.code.voice.resend", "Call me again")
        /// The resend button's title while it counts down. The closure receives the seconds left.
        public var resendCooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            String(localized: "mfa.phoneEnrollment.code.voice.resendCooldown",
                   defaultValue: "Call me again in \(seconds) sec", bundle: ResourceBundle.default)
        }
    }
}

/// Which words fit a phone, by the ways the server can reach it. Pure, so each choice is tested without a screen.
extension PhoneEnrollmentMessages {
    /// What can be said about reaching a phone: by text only, by call only, or either.
    private enum Reach {
        case text, call, textOrCall

        init(_ ways: [PhoneEnrollmentWay]) {
            switch (ways.contains(.text), ways.contains(.voice)) {
            case (true, true): self = .textOrCall
            case (false, true): self = .call
            case (_, false): self = .text
            }
        }
    }

    /// The line under the row's title for a phone that can be reached `ways`.
    func rowDescription(for ways: [PhoneEnrollmentWay]) -> String {
        switch Reach(ways) {
        case .text: return row.description
        case .call: return rowDescriptionCall
        case .textOrCall: return rowDescriptionTextOrCall
        }
    }

    /// The line under the number sheet's title for a phone that can be reached `ways`.
    func numberSubtitle(for ways: [PhoneEnrollmentWay]) -> String {
        switch Reach(ways) {
        case .text: return number.subtitle
        case .call: return number.subtitleCall
        case .textOrCall: return number.subtitleTextOrCall
        }
    }
}

extension PhoneEnrollmentMessages.WaySheet {
    /// The name of a choice.
    func choiceTitle(for way: PhoneEnrollmentWay) -> String {
        switch way {
        case .text: return textMessage
        case .voice: return voiceCall
        }
    }
}

/// The words of the code sheet that depend on how the code was sent.
extension PhoneEnrollmentMessages.CodeSheet {
    /// The line under the title: "sent" for a text, "called" for a call. `number` is where the code went.
    func subtitle(number: String, way: PhoneEnrollmentWay) -> String {
        switch way {
        case .text: return subtitle(number)
        case .voice: return voice.subtitle(number)
        }
    }

    /// Under the boxes when the code was wrong: the message to check, or the call that was heard.
    func invalidCode(for way: PhoneEnrollmentWay) -> String {
        switch way {
        case .text: return invalidCode
        case .voice: return voice.invalidCode
        }
    }

    /// Under the boxes when the code timed out: send a new one, or ask for another call.
    func expiredCode(for way: PhoneEnrollmentWay) -> String {
        switch way {
        case .text: return expiredCode
        case .voice: return voice.expiredCode
        }
    }

    /// The resend button's title when it can be used.
    func resend(for way: PhoneEnrollmentWay) -> String {
        switch way {
        case .text: return resend
        case .voice: return voice.resend
        }
    }

    /// The resend button's title while it counts down.
    func resendCooldown(for way: PhoneEnrollmentWay) -> @Sendable (_ seconds: Int) -> String {
        switch way {
        case .text: return resendCooldown
        case .voice: return voice.resendCooldown
        }
    }
}

extension MfaMessages {
    /// `$0.phoneEnrollment.number.title = "…"`
    public var phoneEnrollment: PhoneEnrollmentMessages {
        get { self[PhoneEnrollmentMessages.self] }
        set { self[PhoneEnrollmentMessages.self] = newValue }
    }
}
