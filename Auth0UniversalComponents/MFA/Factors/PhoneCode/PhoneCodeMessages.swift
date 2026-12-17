import Foundation

/// The phone code factor's copy, for texted and spoken codes. Reach it through `MfaMessages.phoneCodeChallenge`.
/// What depends on how the code was sent lives under ``text`` and ``voice``; the rest is shared.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct PhoneCodeChallengeMessages: MfaFactorMessages {
    /// The words that depend on how the code was sent.
    public struct Delivery: Sendable {
        /// How the factor looks in the factor list.
        public var row: MfaHeaderMessage
        /// The line under the title. The closure receives the phone number as the server masked it.
        public var description: @Sendable (_ number: String) -> String
        private var descriptionUnnamedWord: MfaWord
        /// The line under the title when the server sent no number, so there is nothing to put in ``description``.
        public var descriptionUnnamed: String {
            get { descriptionUnnamedWord.text }
            set { descriptionUnnamedWord = .literal(newValue) }
        }

        init(row: MfaHeaderMessage, description: @escaping @Sendable (_ number: String) -> String,
             descriptionUnnamedKey: String) {
            self.row = row
            self.description = description
            descriptionUnnamedWord = .key(descriptionUnnamedKey)
        }
    }

    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        @Auth0Word("mfa.phoneCodeChallenge.resend.button") public var button: String
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            Auth0Strings.current("mfa.phoneCodeChallenge.resend.cooldown", seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// A code sent by text message.
    public var text = Delivery(
        row: MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.sms.title",
                              descriptionKey: "mfa.authenticatorList.factors.sms.description"),
        description: { number in
            // The end of the number, not all of it: a server that hides every digit leaves nothing to name.
            guard let ending = PhoneNumberEnding.digits(of: number) else {
                return Auth0Strings.current("mfa.phoneCodeChallenge.text.descriptionUnnamed")
            }
            return Auth0Strings.current("mfa.phoneCodeChallenge.text.description", ending)
        },
        descriptionUnnamedKey: "mfa.phoneCodeChallenge.text.descriptionUnnamed")
    /// A code read out in a phone call.
    public var voice = Delivery(
        row: MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.voice.title",
                              descriptionKey: "mfa.authenticatorList.factors.voice.description"),
        description: { number in
            guard let ending = PhoneNumberEnding.digits(of: number) else {
                return Auth0Strings.current("mfa.phoneCodeChallenge.voice.descriptionUnnamed")
            }
            return Auth0Strings.current("mfa.phoneCodeChallenge.voice.description", ending)
        },
        descriptionUnnamedKey: "mfa.phoneCodeChallenge.voice.descriptionUnnamed")
    /// The first line of text.
    @Auth0Word("mfa.phoneCodeChallenge.title") public var title: String
    /// The label above the code boxes.
    @Auth0Word("mfa.phoneCodeChallenge.fieldLabel") public var fieldLabel: String
    /// The button that checks the code.
    @Auth0Word("mfa.phoneCodeChallenge.verify") public var verify: String
    /// Under the boxes when the code was wrong.
    @Auth0Word("mfa.phoneCodeChallenge.invalidCode") public var invalidCode: String
    /// Under the boxes when the code timed out. Verify is off until a new one is sent.
    @Auth0Word("mfa.phoneCodeChallenge.expiredCode") public var expiredCode: String
    /// Under the boxes when the connection dropped while a code was being checked or a new one sent. The code on the
    /// phone still works.
    @Auth0Word("mfa.phoneCodeChallenge.noConnection") public var noConnection: String
    /// Under the boxes when a new code was refused because too many were asked for.
    @Auth0Word("mfa.phoneCodeChallenge.tooManyRequests") public var tooManyRequests: String
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    @Auth0Word("mfa.phoneCodeChallenge.verifyAnotherWay") public var verifyAnotherWay: String

    /// Creates the default words.
    public init() {}

    /// The words for one way of sending.
    func copy(for delivery: PhoneCodeDelivery) -> Delivery {
        switch delivery {
        case .text: return text
        case .voice: return voice
        }
    }

    /// The line under the title, for a number that may be missing.
    func subtitle(number: String, delivery: PhoneCodeDelivery) -> String {
        let words = copy(for: delivery)
        return number.isEmpty ? words.descriptionUnnamed : words.description(number)
    }

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "phoneCodeChallenge"
    /// The default words.
    public static var defaults: PhoneCodeChallengeMessages { PhoneCodeChallengeMessages() }
}

extension MfaMessages {
    /// `$0.phoneCodeChallenge.voice.row.title = "…"`
    public var phoneCodeChallenge: PhoneCodeChallengeMessages {
        get { self[PhoneCodeChallengeMessages.self] }
        set { self[PhoneCodeChallengeMessages.self] = newValue }
    }
}
