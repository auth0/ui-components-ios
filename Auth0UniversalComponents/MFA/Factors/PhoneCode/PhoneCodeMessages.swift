import Foundation

/// The phone code factor's copy, for texted and spoken codes. Reach it through `MfaMessages.phoneCodeChallenge`.
/// What depends on how the code was sent lives under ``text`` and ``voice``; the rest is shared.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct PhoneCodeChallengeMessages: MfaFactorMessages {
    /// The words that depend on how the code was sent.
    public struct Delivery: Sendable {
        /// How the factor looks in the factor list.
        public var row: MfaHeaderMessage
        /// The line under the title. The closure receives the phone number as the server masked it.
        public var description: @Sendable (_ number: String) -> Auth0Text
        /// The line under the title when the server sent no number, so there is nothing to put in ``description``.
        public var descriptionUnnamed: Auth0Text

        init(row: MfaHeaderMessage, description: @escaping @Sendable (_ number: String) -> Auth0Text,
             descriptionUnnamed: Auth0Text) {
            self.row = row
            self.description = description
            self.descriptionUnnamed = descriptionUnnamed
        }
    }

    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        public var button: Auth0Text = .mfa.phoneCodeChallenge.resend.button
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> Auth0Text = { seconds in
            Auth0Text.mfa.phoneCodeChallenge.resend.cooldown(seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// A code sent by text message.
    public var text = Delivery(
        row: MfaHeaderMessage(title: .mfa.authenticatorList.factors.sms.title,
            description: .mfa.authenticatorList.factors.sms.description),
        description: { number in
            // The end of the number, not all of it: a server that hides every digit leaves nothing to name.
            guard let ending = PhoneNumberEnding.digits(of: number) else {
                return Auth0Text.mfa.phoneCodeChallenge.text.descriptionUnnamed
            }
            return Auth0Text.mfa.phoneCodeChallenge.text.description(ending)
        },
        descriptionUnnamed: .mfa.phoneCodeChallenge.text.descriptionUnnamed)
    /// A code read out in a phone call.
    public var voice = Delivery(
        row: MfaHeaderMessage(title: .mfa.authenticatorList.factors.voice.title,
            description: .mfa.authenticatorList.factors.voice.description),
        description: { number in
            guard let ending = PhoneNumberEnding.digits(of: number) else {
                return Auth0Text.mfa.phoneCodeChallenge.voice.descriptionUnnamed
            }
            return Auth0Text.mfa.phoneCodeChallenge.voice.description(ending)
        },
        descriptionUnnamed: .mfa.phoneCodeChallenge.voice.descriptionUnnamed)
    /// The first line of text.
    public var title: Auth0Text = .mfa.phoneCodeChallenge.title
    /// The label above the code boxes.
    public var fieldLabel: Auth0Text = .mfa.phoneCodeChallenge.fieldLabel
    /// The button that checks the code.
    public var verify: Auth0Text = .mfa.phoneCodeChallenge.verify
    /// Under the boxes when the code was wrong.
    public var invalidCode: Auth0Text = .mfa.phoneCodeChallenge.invalidCode
    /// Under the boxes when the code timed out. Verify is off until a new one is sent.
    public var expiredCode: Auth0Text = .mfa.phoneCodeChallenge.expiredCode
    /// Under the boxes when the connection dropped while a code was being checked or a new one sent. The code on the
    /// phone still works.
    public var noConnection: Auth0Text = .mfa.phoneCodeChallenge.noConnection
    /// Under the boxes when a new code was refused because too many were asked for.
    public var tooManyRequests: Auth0Text = .mfa.phoneCodeChallenge.tooManyRequests
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    public var verifyAnotherWay: Auth0Text = .mfa.phoneCodeChallenge.verifyAnotherWay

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
    func subtitle(number: String, delivery: PhoneCodeDelivery) -> Auth0Text {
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
