import Foundation

/// The push factor's copy. Reach it through `MfaMessages.pushChallenge`.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct PushChallengeMessages: MfaFactorMessages {
    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        public var button: Auth0Text = .mfa.pushChallenge.resend.button
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> Auth0Text = { seconds in
            Auth0Text.mfa.pushChallenge.resend.cooldown(seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(title: .mfa.authenticatorList.factors.push.title,
        description: .mfa.authenticatorList.factors.push.description)
    /// The first line of text.
    public var title: Auth0Text = .mfa.pushChallenge.title
    /// The explanation under the title. The closure receives the device's name. It names no app, because a customer
    /// may ship its own authenticator.
    public var description: @Sendable (_ device: String) -> Auth0Text = { device in
        Auth0Text.mfa.pushChallenge.description(device)
    }
    /// The explanation when the server sent no device name, so there is nothing to put in ``description``.
    public var descriptionUnnamed: Auth0Text = .mfa.pushChallenge.descriptionUnnamed
    /// Under the spinner, and read out by VoiceOver.
    public var waiting: Auth0Text = .mfa.pushChallenge.waiting
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    public var verifyAnotherWay: Auth0Text = .mfa.pushChallenge.verifyAnotherWay

    /// Creates the default words.
    public init() {}

    /// The explanation for a device that may have no name.
    func subtitle(device: String) -> Auth0Text {
        device.isEmpty ? descriptionUnnamed : description(device)
    }

    /// What VoiceOver reads for the waiting indicator, without a dangling comma when there is no name.
    func waitingLabel(device: String) -> Auth0Text {
        device.isEmpty ? waiting : Auth0Text.mfa.pushChallenge.waitingLabel(waiting, device)
    }

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "pushChallenge"
    /// The default words.
    public static var defaults: PushChallengeMessages { PushChallengeMessages() }
}

extension MfaMessages {
    /// `$0.pushChallenge.description = { device in … }`
    public var pushChallenge: PushChallengeMessages {
        get { self[PushChallengeMessages.self] }
        set { self[PushChallengeMessages.self] = newValue }
    }
}
