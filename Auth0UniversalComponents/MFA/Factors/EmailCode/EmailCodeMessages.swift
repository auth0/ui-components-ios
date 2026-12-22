import Foundation

/// The email code factor's copy. Reach it through `MfaMessages.emailCodeChallenge`.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct EmailCodeChallengeMessages: MfaFactorMessages {
    /// The resend button's words.
    public struct Resend: Sendable {
        /// The button's title when it can be used.
        public var button: Auth0Text = .mfa.emailCodeChallenge.resend.button
        /// The button's title while it is counting down. The closure receives the seconds left.
        public var cooldown: @Sendable (_ seconds: Int) -> Auth0Text = { seconds in
            Auth0Text.mfa.emailCodeChallenge.resend.cooldown(seconds)
        }

        /// Creates the default words.
        public init() {}
    }

    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(title: .mfa.authenticatorList.factors.email.title,
        description: .mfa.authenticatorList.factors.email.description)
    /// The first line of text.
    public var title: Auth0Text = .mfa.emailCodeChallenge.title
    /// The line under the title. The closure receives the address as the server masked it.
    public var description: @Sendable (_ address: String) -> Auth0Text = { address in
        Auth0Text.mfa.emailCodeChallenge.description(address)
    }
    /// The line under the title when the server sent no address, so there is nothing to put in ``description``.
    public var descriptionUnnamed: Auth0Text = .mfa.emailCodeChallenge.descriptionUnnamed
    /// The label above the code boxes.
    public var fieldLabel: Auth0Text = .mfa.emailCodeChallenge.fieldLabel
    /// The button that checks the code.
    public var verify: Auth0Text = .mfa.emailCodeChallenge.verify
    /// Under the boxes when the code was wrong.
    public var invalidCode: Auth0Text = .mfa.emailCodeChallenge.invalidCode
    /// Under the boxes when the code timed out. Verify is off until a new one is sent.
    public var expiredCode: Auth0Text = .mfa.emailCodeChallenge.expiredCode
    /// Under the boxes when the connection dropped while a code was being checked or a new one sent. The code in the
    /// inbox still works.
    public var noConnection: Auth0Text = .mfa.emailCodeChallenge.noConnection
    /// Under the boxes when a new code was refused because too many were asked for.
    public var tooManyRequests: Auth0Text = .mfa.emailCodeChallenge.tooManyRequests
    /// The resend button's words.
    public var resend = Resend()
    /// The link that goes back to the factor list.
    public var verifyAnotherWay: Auth0Text = .mfa.emailCodeChallenge.verifyAnotherWay

    /// Creates the default words.
    public init() {}

    /// The line under the title, for an address that may be missing.
    func subtitle(address: String) -> Auth0Text {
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
