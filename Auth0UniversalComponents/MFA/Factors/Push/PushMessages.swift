import Foundation

/// The push factor's copy. Reach it through `MfaMessages.pushChallenge`.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct PushChallengeMessages: MfaFactorMessages {
    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        @Auth0Word("mfa.pushChallenge.resend.button") public var button: String
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            Auth0Strings.current("mfa.pushChallenge.resend.cooldown", seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.push.title",
                                      descriptionKey: "mfa.authenticatorList.factors.push.description")
    /// The first line of text.
    @Auth0Word("mfa.pushChallenge.title") public var title: String
    /// The explanation under the title. The closure receives the device's name. It names no app, because a customer
    /// may ship its own authenticator.
    public var description: @Sendable (_ device: String) -> String = { device in
        Auth0Strings.current("mfa.pushChallenge.description", device)
    }
    /// The explanation when the server sent no device name, so there is nothing to put in ``description``.
    @Auth0Word("mfa.pushChallenge.descriptionUnnamed") public var descriptionUnnamed: String
    /// Under the spinner, and read out by VoiceOver.
    @Auth0Word("mfa.pushChallenge.waiting") public var waiting: String
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    @Auth0Word("mfa.pushChallenge.verifyAnotherWay") public var verifyAnotherWay: String

    /// Creates the default words.
    public init() {}

    /// The explanation for a device that may have no name.
    func subtitle(device: String) -> String {
        device.isEmpty ? descriptionUnnamed : description(device)
    }

    /// What VoiceOver reads for the waiting indicator, without a dangling comma when there is no name.
    func waitingLabel(device: String) -> String {
        device.isEmpty ? waiting : Auth0Strings.current("mfa.pushChallenge.waitingLabel", waiting, device)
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
