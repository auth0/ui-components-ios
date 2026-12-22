import Foundation

/// The authenticator app factor's copy. Reach it through `MfaMessages.totpChallenge`. It names no app, because a
/// customer may ship its own authenticator.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct TotpChallengeMessages: MfaFactorMessages {
    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(title: .mfa.authenticatorList.factors.totp.title,
        description: .mfa.authenticatorList.factors.totp.description)
    /// The first line of text.
    public var title: Auth0Text = .mfa.totpChallenge.title
    /// The line under the title.
    public var subtitle: Auth0Text = .mfa.totpChallenge.subtitle
    /// The label above the code boxes.
    public var fieldLabel: Auth0Text = .mfa.totpChallenge.fieldLabel
    /// The button that checks the code.
    public var verify: Auth0Text = .mfa.totpChallenge.verify
    /// Under the boxes when the code was wrong.
    public var invalidCode: Auth0Text = .mfa.totpChallenge.invalidCode
    /// Under the boxes when the connection dropped while the code was being checked.
    public var noConnection: Auth0Text = .mfa.totpChallenge.noConnection
    /// The link that goes back to the factor list.
    public var verifyAnotherWay: Auth0Text = .mfa.totpChallenge.verifyAnotherWay

    /// Creates the default words.
    public init() {}

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "totpChallenge"
    /// The default words.
    public static var defaults: TotpChallengeMessages { TotpChallengeMessages() }
}

extension MfaMessages {
    /// `$0.totpChallenge.subtitle = "…"`
    public var totpChallenge: TotpChallengeMessages {
        get { self[TotpChallengeMessages.self] }
        set { self[TotpChallengeMessages.self] = newValue }
    }
}
