import Foundation

/// The authenticator app factor's copy. Reach it through `MfaMessages.totpChallenge`. It names no app, because a
/// customer may ship its own authenticator.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct TotpChallengeMessages: MfaFactorMessages {
    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.totp.title",
                                      descriptionKey: "mfa.authenticatorList.factors.totp.description")
    /// The first line of text.
    @Auth0Word("mfa.totpChallenge.title") public var title: String
    /// The line under the title.
    @Auth0Word("mfa.totpChallenge.subtitle") public var subtitle: String
    /// The label above the code boxes.
    @Auth0Word("mfa.totpChallenge.fieldLabel") public var fieldLabel: String
    /// The button that checks the code.
    @Auth0Word("mfa.totpChallenge.verify") public var verify: String
    /// Under the boxes when the code was wrong.
    @Auth0Word("mfa.totpChallenge.invalidCode") public var invalidCode: String
    /// Under the boxes when the connection dropped while the code was being checked.
    @Auth0Word("mfa.totpChallenge.noConnection") public var noConnection: String
    /// The link that goes back to the factor list.
    @Auth0Word("mfa.totpChallenge.verifyAnotherWay") public var verifyAnotherWay: String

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
