import Foundation

/// The email code factor's copy. Reach it through `MfaMessages.emailCodeChallenge`.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct EmailCodeChallengeMessages: MfaFactorMessages {
    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        @Auth0Word("mfa.emailCodeChallenge.resend.button") public var button: String
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> String = { seconds in
            Auth0Strings.current("mfa.emailCodeChallenge.resend.cooldown", seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.email.title",
                                      descriptionKey: "mfa.authenticatorList.factors.email.description")
    /// The first line of text.
    @Auth0Word("mfa.emailCodeChallenge.title") public var title: String
    /// The line under the title. The closure receives the address as the server masked it.
    public var description: @Sendable (_ address: String) -> String = { address in
        Auth0Strings.current("mfa.emailCodeChallenge.description", address)
    }
    /// The line under the title when the server sent no address, so there is nothing to put in ``description``.
    @Auth0Word("mfa.emailCodeChallenge.descriptionUnnamed") public var descriptionUnnamed: String
    /// The label above the code boxes.
    @Auth0Word("mfa.emailCodeChallenge.fieldLabel") public var fieldLabel: String
    /// The button that checks the code.
    @Auth0Word("mfa.emailCodeChallenge.verify") public var verify: String
    /// Under the boxes when the code was wrong.
    @Auth0Word("mfa.emailCodeChallenge.invalidCode") public var invalidCode: String
    /// Under the boxes when the code timed out. Verify is off until a new one is sent.
    @Auth0Word("mfa.emailCodeChallenge.expiredCode") public var expiredCode: String
    /// Under the boxes when the connection dropped while a code was being checked or a new one sent. The code in the
    /// inbox still works.
    @Auth0Word("mfa.emailCodeChallenge.noConnection") public var noConnection: String
    /// Under the boxes when a new code was refused because too many were asked for.
    @Auth0Word("mfa.emailCodeChallenge.tooManyRequests") public var tooManyRequests: String
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    @Auth0Word("mfa.emailCodeChallenge.verifyAnotherWay") public var verifyAnotherWay: String

    /// Creates the default words.
    public init() {}

    /// The line under the title, for an address that may be missing.
    func subtitle(address: String) -> String {
        address.isEmpty ? descriptionUnnamed : description(address)
    }

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "emailCodeChallenge"
    /// The default words.
    public static var defaults: EmailCodeChallengeMessages { EmailCodeChallengeMessages() }
}

extension MfaMessages {
    /// `$0.emailCodeChallenge.row.title = "…"`
    public var emailCodeChallenge: EmailCodeChallengeMessages {
        get { self[EmailCodeChallengeMessages.self] }
        set { self[EmailCodeChallengeMessages.self] = newValue }
    }
}
