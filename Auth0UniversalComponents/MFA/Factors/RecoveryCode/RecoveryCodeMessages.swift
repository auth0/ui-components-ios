import Foundation

/// The recovery code factor's copy. Reach it through `MfaMessages.recoveryCodeChallenge`.
///
/// The SDK's own words are looked up when a screen draws, in the language in use then (see `Auth0Strings`).
public struct RecoveryCodeChallengeMessages: MfaFactorMessages {
    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(title: .mfa.authenticatorList.factors.recoveryCode.title,
        description: .mfa.authenticatorList.factors.recoveryCode.description)
    /// The first line of text.
    public var title: Auth0Text = .mfa.recoveryCodeChallenge.title
    /// The line under the title.
    public var description: Auth0Text = .mfa.recoveryCodeChallenge.description
    /// The label above the field, for the code being typed and for the new one.
    public var fieldLabel: Auth0Text = .mfa.recoveryCodeChallenge.fieldLabel
    /// What the empty field says.
    public var placeholder: Auth0Text = .mfa.recoveryCodeChallenge.placeholder
    /// The button that checks the code, and the one that confirms the new code is saved.
    public var continueButton: Auth0Text = .mfa.recoveryCodeChallenge.continue
    /// Under the field when the code was wrong.
    public var invalidCode: Auth0Text = .mfa.recoveryCodeChallenge.invalidCode
    /// The link that goes back to the factor list.
    public var verifyAnotherWay: Auth0Text = .mfa.recoveryCodeChallenge.verifyAnotherWay
    /// The first line of the screen that shows the new code.
    public var saveTitle: Auth0Text = .mfa.recoveryCodeChallenge.saveTitle
    /// The line under it.
    public var saveDescription: Auth0Text = .mfa.recoveryCodeChallenge.saveDescription
    /// The small line under the new code.
    public var saveHelper: Auth0Text = .mfa.recoveryCodeChallenge.saveHelper
    /// The checkbox above Continue, which has to be ticked first.
    public var savedConfirmation: Auth0Text = .mfa.recoveryCodeChallenge.savedConfirmation
    /// The button on the sheet that asks for the new code again, when the connection dropped before it arrived.
    public var tryAgain: Auth0Text = .mfa.recoveryCodeChallenge.tryAgain
    /// What the bubble over the copy button says.
    public var copied: Auth0Text = .mfa.recoveryCodeChallenge.copied
    /// What VoiceOver calls the copy button.
    public var copyCode: Auth0Text = .mfa.recoveryCodeChallenge.copyCode

    /// Creates the default words.
    public init() {}

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "recoveryCodeChallenge"
    /// The default words.
    public static var defaults: RecoveryCodeChallengeMessages { RecoveryCodeChallengeMessages() }
}

extension MfaMessages {
    /// `$0.recoveryCodeChallenge.title = "…"`
    public var recoveryCodeChallenge: RecoveryCodeChallengeMessages {
        get { self[RecoveryCodeChallengeMessages.self] }
        set { self[RecoveryCodeChallengeMessages.self] = newValue }
    }
}
