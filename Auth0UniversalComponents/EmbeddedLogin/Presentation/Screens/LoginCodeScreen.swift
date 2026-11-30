import SwiftUI

/// One-time code entry. With a password on offer too, "OR" and a button for it sit under Resend, as on the first
/// screen.
public struct LoginCodeScreen: View {
    let title: String
    let subtitle: String?
    /// How many lines the subtitle may take; `nil` wraps. The default keeps it to one, truncated in the middle.
    let subtitleLineLimit: Int?
    let fieldLabel: String
    let digitCount: Int
    let isLoading: Bool
    /// Rejection to show under the boxes. Hidden once the user retypes, unless the code expired.
    let errorMessage: String?
    /// The code timed out: only a new one helps. Verify stays off, Resend is offered at once, and the error stays.
    let isCodeExpired: Bool
    let onVerify: (String) -> Void
    let onEdit: (() -> Void)?
    /// `nil` hides the resend row.
    let onResend: (() -> Void)?
    /// What the resend button says; `nil` is "Resend Code".
    let resendTitle: String?
    /// `nil` hides the way to a password.
    let onUsePassword: (() -> Void)?
    let usePasswordTitle: String
    let usePasswordIcon: Image?
    /// The words of the "skip" action under Resend, e.g. "Skip for now". `nil` hides it.
    let skipTitle: String?
    /// Called when the user skips the code. `nil` hides the action.
    let onSkip: (() -> Void)?
    /// What VoiceOver adds after the skip action's title. `nil` adds nothing.
    let skipHint: String?

    @Environment(\.auth0Theme) private var theme
    @State private var code = ""
    @State private var suppressError = false
    /// What the last tap asked for, so only that button answers the request in flight. Every tap sets it, so a tap the
    /// coordinator ignored can't leave the wrong button spinning for a later request.
    @State private var pending: Pending?

    private enum Pending { case verify, newCode, password, skip }

    /// Creates the code screen.
    ///
    /// - Parameters:
    ///   - title: The heading over the code boxes.
    ///   - subtitle: The line under the heading, e.g. where the code was sent. `nil` shows none.
    ///   - subtitleLineLimit: How many lines the subtitle may take; `nil` wraps. The default keeps it to one,
    ///     truncated in the middle.
    ///   - fieldLabel: The label over the code boxes.
    ///   - digitCount: How many digits the code has.
    ///   - isLoading: A request is on its way: the button that started it shows a spinner, and the screen is locked.
    ///   - errorMessage: Rejection to show under the boxes. Hidden once the user retypes, unless the code expired.
    ///   - isCodeExpired: The code timed out: only a new one helps. Verify stays off, Resend is offered at once, and
    ///     the error stays.
    ///   - onVerify: Called with the code the user entered.
    ///   - onEdit: Called when the user taps Edit beside the subtitle, to change where the code went. `nil` hides Edit.
    ///   - onResend: Called when the user asks for a new code. `nil` hides the resend row.
    ///   - onUsePassword: Called when the user chooses a password instead. `nil` hides the way to a password.
    ///   - usePasswordTitle: The words of the button for a password.
    ///   - usePasswordIcon: The icon on the button for a password. `nil` shows none.
    ///   - skipTitle: The words of the "skip" action under Resend, e.g. "Skip for now". `nil` hides the action.
    ///   - onSkip: Called when the user skips the code, for example to create the account without verifying this
    ///     identifier. `nil` hides the action. It needs `skipTitle` as well, and is off while `isLoading`.
    ///   - skipHint: What VoiceOver adds after the skip title, in plain words and naming what is left out, e.g.
    ///     "Creates your account without verifying your phone number". `nil` adds nothing.
    public init(title: String = "Enter the 6-digit code",
                subtitle: String? = nil,
                subtitleLineLimit: Int? = 1,
                fieldLabel: String = "One-Time Passcode",
                digitCount: Int = 6,
                isLoading: Bool = false,
                errorMessage: String? = nil,
                isCodeExpired: Bool = false,
                onVerify: @escaping (String) -> Void,
                onEdit: (() -> Void)? = nil,
                onResend: (() -> Void)? = nil,
                resendTitle: String? = nil,
                onUsePassword: (() -> Void)? = nil,
                usePasswordTitle: String = "Continue with a password",
                usePasswordIcon: Image? = nil,
                skipTitle: String? = nil,
                onSkip: (() -> Void)? = nil,
                skipHint: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.subtitleLineLimit = subtitleLineLimit
        self.fieldLabel = fieldLabel
        self.digitCount = digitCount
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isCodeExpired = isCodeExpired
        self.onVerify = onVerify
        self.onEdit = onEdit
        self.onResend = onResend
        self.resendTitle = resendTitle
        self.onUsePassword = onUsePassword
        self.usePasswordTitle = usePasswordTitle
        self.usePasswordIcon = usePasswordIcon
        self.skipTitle = skipTitle
        self.onSkip = onSkip
        self.skipHint = skipHint
    }

    private var activeError: String? { suppressError && !isCodeExpired ? nil : errorMessage }

    private func verify(_ code: String) {
        pending = .verify
        onVerify(code)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: title, subtitle: subtitle, subtitleLineLimit: subtitleLineLimit,
                              isEditEnabled: !isLoading, onEdit: onEdit)

            CodeEntryForm(code: $code, digitCount: digitCount, fieldLabel: fieldLabel,
                          isVerifying: isLoading && (pending == nil || pending == .verify), isLocked: isLoading,
                          error: activeError, canVerify: !isCodeExpired && !isLoading, onVerify: verify) {
                VStack(spacing: theme.spacing.md) {
                    if let onResend {
                        LoginResendButton(isBusy: isLoading, isAvailableNow: isCodeExpired, title: resendTitle) {
                            // The expired code is no use once a new one is on its way.
                            if isCodeExpired { code = "" }
                            pending = .newCode
                            onResend()
                        }
                    }
                    if let onUsePassword {
                        LoginMethodDivider()
                        LoginSecondaryButton(usePasswordTitle, icon: usePasswordIcon,
                                             isLoading: isLoading && pending == .password, isEnabled: !isLoading) {
                            pending = .password
                            onUsePassword()
                        }
                    }
                    if let onSkip, let skipTitle {
                        LoginSkipButton(skipTitle, hint: skipHint, isLoading: isLoading && pending == .skip,
                                        isEnabled: !isLoading) {
                            pending = .skip
                            onSkip()
                        }
                    }
                }
            }

            Spacer()
        }
        .embeddedScreenChrome(theme: theme, scrolls: true)
        .onChangeCompat(of: code) { _ in suppressError = true }
        .onChangeCompat(of: errorMessage) { if $0 != nil { suppressError = false } }
        .onChangeCompat(of: isLoading) { if !$0 { pending = nil } }
    }
}

#Preview("Code") {
    LoginCodeScreen(subtitle: "From sarah.doe@atko.email", onVerify: { _ in }, onEdit: {}, onResend: {})
}

#Preview("Code – or a password") {
    LoginCodeScreen(subtitle: "From sarah.doe@atko.email", onVerify: { _ in }, onEdit: {}, onResend: {},
                    onUsePassword: {}, usePasswordIcon: LoginChannel.password.continueIcon)
}

#Preview("Code – rejected") {
    LoginCodeScreen(subtitle: "From sarah.doe@atko.email", errorMessage: AuthFailure.invalidCode.message(for: .email),
                    onVerify: { _ in }, onEdit: {}, onResend: {})
}

#Preview("Phone code – verifying") {
    LoginCodeScreen(subtitle: "From (4**)***-*900", isLoading: true, onVerify: { _ in }, onEdit: {}, onResend: {})
}

#Preview("Phone code – expired") {
    LoginCodeScreen(subtitle: "From (4**)***-*900", errorMessage: AuthFailure.codeExpired.message(for: .phone),
                    isCodeExpired: true, onVerify: { _ in }, onEdit: {}, onResend: {})
}

#Preview("Code – skip for now") {
    LoginCodeScreen(subtitle: "Sent to +1 ***-***-4567", onVerify: { _ in }, onEdit: {}, onResend: {},
                    skipTitle: "Skip for now", onSkip: {},
                    skipHint: "Creates your account without verifying your phone number")
}

#Preview("Code – skip for now, verifying") {
    LoginCodeScreen(subtitle: "Sent to +1 ***-***-4567", isLoading: true, onVerify: { _ in }, onEdit: {},
                    onResend: {}, skipTitle: "Skip for now", onSkip: {})
}
