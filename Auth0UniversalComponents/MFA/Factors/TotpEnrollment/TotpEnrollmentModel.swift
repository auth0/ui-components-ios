import Foundation

/// The sheet that sets an authenticator app up: the key to scan or type, and the field for the first code.
struct TotpEnrollmentModel: MfaFactorModel, Equatable {
    /// Which of the three sheets shows: the QR code, the key to type in, or the first code.
    let step: TotpEnrollmentStep
    /// What to show as a QR code and as text. `nil` until the server has issued it, or when asking failed: then the
    /// sheet only offers Try again.
    let key: TotpEnrollmentKey?
    /// How many digits the code has.
    let codeLength: Int
    /// A request is running (the key, or a submitted code): show progress on the button and lock the sheet.
    let isBusy: Bool
    /// The last code was wrong. Cleared when another code is submitted.
    let isCodeRejected: Bool
    /// `.network` when the connection dropped: the sheet stays and the same step can be tried again.
    let requestError: MfaError?
    /// "Can't scan the QR code?": goes from the QR code to the key.
    let showKey: MfaAction<Void>
    /// "Scan the QR code instead": goes back from the key to the QR code.
    let showScan: MfaAction<Void>
    /// Continue on the QR code or the key: goes on to the code.
    let proceed: MfaAction<Void>
    /// Checks the first code. Pass all `codeLength` digits; anything else is ignored.
    let submit: MfaAction<String>
    /// Asks for the key again, after a lost connection.
    let retry: MfaAction<Void>
    /// Goes back to the list. Does nothing while `isBusy`.
    let switchFactor: MfaAction<Void>
    /// Ends the flow as cancelled.
    let cancel: MfaAction<Void>

    init(step: TotpEnrollmentStep = .scan, key: TotpEnrollmentKey? = nil, codeLength: Int = 6, isBusy: Bool = false,
         isCodeRejected: Bool = false, requestError: MfaError? = nil,
         showKey: MfaAction<Void> = .none, showScan: MfaAction<Void> = .none, proceed: MfaAction<Void> = .none,
         submit: MfaAction<String> = .init { _ in }, retry: MfaAction<Void> = .none,
         switchFactor: MfaAction<Void> = .none, cancel: MfaAction<Void> = .none) {
        self.step = step
        self.key = key
        self.codeLength = codeLength
        self.isBusy = isBusy
        self.isCodeRejected = isCodeRejected
        self.requestError = requestError
        self.showKey = showKey
        self.showScan = showScan
        self.proceed = proceed
        self.submit = submit
        self.retry = retry
        self.switchFactor = switchFactor
        self.cancel = cancel
    }
}

extension MfaFactorID {
    /// Set up an authenticator app, at the end of sign-up.
    public static let totpEnrollment: MfaFactorID = "totpEnrollment"
}
