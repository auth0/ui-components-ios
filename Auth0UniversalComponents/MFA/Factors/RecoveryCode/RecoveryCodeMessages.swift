import Foundation

/// The recovery code factor's copy. Reach it through `MfaMessages.recoveryCodeChallenge`.
///
/// The words are looked up when they are read, in the language in use then (see `Auth0Strings`).
public struct RecoveryCodeChallengeMessages: MfaFactorMessages {
    /// How the factor looks in the factor list.
    public var row = MfaHeaderMessage(titleKey: "mfa.authenticatorList.factors.recoveryCode.title",
                                      descriptionKey: "mfa.authenticatorList.factors.recoveryCode.description")
    /// The first line of text.
    @Auth0Word("mfa.recoveryCodeChallenge.title") public var title: String
    /// The line under the title.
    @Auth0Word("mfa.recoveryCodeChallenge.description") public var description: String
    /// The label above the field, for the code being typed and for the new one.
    @Auth0Word("mfa.recoveryCodeChallenge.fieldLabel") public var fieldLabel: String
    /// What the empty field says.
    @Auth0Word("mfa.recoveryCodeChallenge.placeholder") public var placeholder: String
    /// The button that checks the code, and the one that confirms the new code is saved.
    @Auth0Word("mfa.recoveryCodeChallenge.continue") public var continueButton: String
    /// Under the field when the code was wrong.
    @Auth0Word("mfa.recoveryCodeChallenge.invalidCode") public var invalidCode: String
    /// The link that goes back to the factor list.
    @Auth0Word("mfa.recoveryCodeChallenge.verifyAnotherWay") public var verifyAnotherWay: String
    /// The first line of the screen that shows the new code.
    @Auth0Word("mfa.recoveryCodeChallenge.saveTitle") public var saveTitle: String
    /// The line under it.
    @Auth0Word("mfa.recoveryCodeChallenge.saveDescription") public var saveDescription: String
    /// The small line under the new code.
    @Auth0Word("mfa.recoveryCodeChallenge.saveHelper") public var saveHelper: String
    /// The checkbox above Continue, which has to be ticked first.
    @Auth0Word("mfa.recoveryCodeChallenge.savedConfirmation") public var savedConfirmation: String
    /// What the bubble over the copy button says.
    @Auth0Word("mfa.recoveryCodeChallenge.copied") public var copied: String
    /// What VoiceOver calls the copy button.
    @Auth0Word("mfa.recoveryCodeChallenge.copyCode") public var copyCode: String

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
