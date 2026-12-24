import Foundation

private func text(_ key: StaticString, _ defaultValue: String.LocalizationValue) -> String {
    String(localized: key, defaultValue: defaultValue, bundle: ResourceBundle.default)
}

/// The words of setting an authenticator app up, over its three sheets: the QR code, the key to type in, and the first
/// code. Reach them through `MfaMessages.totpEnrollment`. They name no app, because a customer may ship its own
/// authenticator.
public struct TotpEnrollmentMessages: MfaFactorMessages {
    /// How the set-up looks in the list of things to set up.
    public var row = MfaHeaderMessage(
        title: text("mfa.totpEnrollment.row.title", "Authenticator app"),
        description: text("mfa.totpEnrollment.row.description",
                          "Enter a code from an app like Google Authenticator"))
    /// What the row says instead of a chevron.
    public var rowAction = text("mfa.totpEnrollment.rowAction", "Set up")
    /// What VoiceOver says for the close button of each sheet, which goes back to the list.
    public var close = text("mfa.totpEnrollment.close", "Close")
    /// The button at the bottom of every sheet: on from the QR code or the key, and checks the code.
    public var continueButton = text("mfa.totpEnrollment.continue", "Continue")

    /// The first line of the QR code and key sheets.
    public var title = text("mfa.totpEnrollment.title", "Set up an authenticator app")
    /// The line under the title on the QR code sheet.
    public var scanQRSubtitle = text("mfa.totpEnrollment.scanQRSubtitle",
                                     "Scan this QR code with an authenticator app, like Google Authenticator.")
    /// The line under the title on the sheet with the key to type in.
    public var copyCodeSubtitle = text("mfa.totpEnrollment.copyCodeSubtitle",
                                       "Copy this key, paste it into your authenticator app, then tap Continue.")
    /// The label above the key.
    public var setupKey = text("mfa.totpEnrollment.setupKey", "Setup key")
    /// The link under the QR code that goes to the key.
    public var cantScan = text("mfa.totpEnrollment.cantScan", "Can't scan the QR code?")
    /// The button that copies the key.
    public var copyKey = text("mfa.totpEnrollment.copyKey", "Copy key")
    /// What the copy button says for a moment after it copied.
    public var copied = text("mfa.totpEnrollment.copied", "Copied")
    /// What VoiceOver calls the small copy button in the key's field.
    public var copyKeyLabel = text("mfa.totpEnrollment.copyKeyLabel", "Copy setup key")
    /// The link under the key that goes back to the QR code.
    public var scanInstead = text("mfa.totpEnrollment.scanInstead", "Scan the QR code instead")
    /// The button that asks for the key again after the connection dropped before it came.
    public var tryAgain = text("mfa.totpEnrollment.tryAgain", "Try again")

    /// The first line of the code sheet.
    public var codeTitle = text("mfa.totpEnrollment.code.title", "Enter the 6-digit code")
    /// The line under it.
    public var codeSubtitle = text("mfa.totpEnrollment.code.subtitle", "Open your authenticator app to see the code.")
    /// The label above the code boxes.
    public var fieldLabel = text("mfa.totpEnrollment.code.fieldLabel", "One-time code")
    /// Under the boxes when the code was wrong.
    public var invalidCode = text("mfa.totpEnrollment.code.invalidCode",
                                  "Invalid Code. Please double check the code in your authenticator app.")
    /// Under the boxes when the connection dropped while the code was being checked.
    public var noConnection = text("mfa.totpEnrollment.code.noConnection",
                                   "No connection. Check your connection and try again.")

    /// Identifies these words inside ``MfaMessages``.
    public static let key = "totpEnrollment"
    /// The default words.
    public static var defaults: TotpEnrollmentMessages { TotpEnrollmentMessages() }
}

extension MfaMessages {
    /// `$0.totpEnrollment.title = "…"`
    public var totpEnrollment: TotpEnrollmentMessages {
        get { self[TotpEnrollmentMessages.self] }
        set { self[TotpEnrollmentMessages.self] = newValue }
    }
}
