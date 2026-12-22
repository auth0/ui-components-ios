import SwiftUI

/// One-time code entry. With a password on offer too, "OR" and a button for it sit under Resend, as on the first
/// screen.
public struct LoginCodeScreen: View {
    let title: Auth0Text
    let subtitle: Auth0Text?
    /// How many lines the subtitle may take; `nil` wraps. The default keeps it to one, truncated in the middle.
    let subtitleLineLimit: Int?
    let fieldLabel: Auth0Text
    let digitCount: Int
    let isLoading: Bool
    /// Rejection to show under the boxes. Hidden once the user retypes, unless the code expired.
    let errorMessage: Auth0Text?
    /// The code timed out: only a new one helps. Verify stays off, Resend is offered at once, and the error stays.
    let isCodeExpired: Bool
    let onVerify: (String) -> Void
    let onEdit: (() -> Void)?
    /// `nil` hides the resend row.
    let onResend: (() -> Void)?
    /// What the resend button says; `nil` is "Resend Code".
    let resendTitle: Auth0Text?
    /// `nil` hides the way to a password.
    let onUsePassword: (() -> Void)?
    let usePasswordTitle: Auth0Text
    let usePasswordIcon: Image?

    @Environment(\.auth0Theme) private var theme

    @Environment(\.auth0Strings) private var strings
    @State private var code = ""
    @State private var suppressError = false
    /// What the last tap asked for, so only that button answers the request in flight. Every tap sets it, so a tap the
    /// coordinator ignored can't leave the wrong button spinning for a later request.
    @State private var pending: Pending?

    private enum Pending { case verify, newCode, password }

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
    public init(title: any Auth0TextConvertible = Auth0Text.login.code.title,
                subtitle: (any Auth0TextConvertible)? = nil,
                subtitleLineLimit: Int? = 1,
                fieldLabel: any Auth0TextConvertible = Auth0Text.login.code.fieldLabel,
                digitCount: Int = 6,
                isLoading: Bool = false,
                errorMessage: (any Auth0TextConvertible)? = nil,
                isCodeExpired: Bool = false,
                onVerify: @escaping (String) -> Void,
                onEdit: (() -> Void)? = nil,
                onResend: (() -> Void)? = nil,
                resendTitle: (any Auth0TextConvertible)? = nil,
                onUsePassword: (() -> Void)? = nil,
                usePasswordTitle: any Auth0TextConvertible = Auth0Text.login.continueWithPassword,
                usePasswordIcon: Image? = nil) {
        self.title = title.auth0Text
        self.subtitle = subtitle?.auth0Text
        self.subtitleLineLimit = subtitleLineLimit
        self.fieldLabel = fieldLabel.auth0Text
        self.digitCount = digitCount
        self.isLoading = isLoading
        self.errorMessage = errorMessage?.auth0Text
        self.isCodeExpired = isCodeExpired
        self.onVerify = onVerify
        self.onEdit = onEdit
        self.onResend = onResend
        self.resendTitle = resendTitle?.auth0Text
        self.onUsePassword = onUsePassword
        self.usePasswordTitle = usePasswordTitle.auth0Text
        self.usePasswordIcon = usePasswordIcon
    }

    private var activeError: Auth0Text? { suppressError && !isCodeExpired ? nil : errorMessage }

    private func verify(_ code: String) {
        pending = .verify
        onVerify(code)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginScreenHeader(title: strings(title), subtitle: strings(subtitle), subtitleLineLimit: subtitleLineLimit,
                              isEditEnabled: !isLoading, onEdit: onEdit)

            CodeEntryForm(code: $code, digitCount: digitCount, fieldLabel: strings(fieldLabel),
                          isVerifying: isLoading && (pending == nil || pending == .verify), isLocked: isLoading,
                          error: strings(activeError), canVerify: !isCodeExpired && !isLoading, onVerify: verify) {
                VStack(spacing: theme.spacing.md) {
                    if let onResend {
                        LoginResendButton(isBusy: isLoading, isAvailableNow: isCodeExpired,
                                          title: strings(resendTitle)) {
                            // The expired code is no use once a new one is on its way.
                            if isCodeExpired { code = "" }
                            pending = .newCode
                            onResend()
                        }
                    }
                    if let onUsePassword {
                        LoginMethodDivider()
                        LoginSecondaryButton(strings(usePasswordTitle), icon: usePasswordIcon,
                                             isLoading: isLoading && pending == .password, isEnabled: !isLoading) {
                            pending = .password
                            onUsePassword()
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
