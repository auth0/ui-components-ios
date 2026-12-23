import SwiftUI

/// Setting an authenticator app up, as the design lays it out: three bottom sheets, one after the other, each with
/// **Continue** pinned at the bottom.
///
/// 1. **The QR code**, with "Can't scan the QR code?" under it.
/// 2. **The key** to type in by hand: the key in a field with a copy icon, **Copy key**, and "Scan the QR code
///    instead" to go back to the QR code.
/// 3. **The first code**: the digit boxes. **Continue** shows the loader while the code is checked, and the sheet
///    can't be dismissed meanwhile (`TotpEnrollmentFactor.isBusy`).
///
/// It is the content of a sheet the host presents over the list, so it draws no screen of its own. When the connection
/// drops before the key comes, the sheet says so and **Try again** asks again.
struct MfaTotpEnrollmentSheet: View {
    let model: TotpEnrollmentModel
    let messages: MfaMessages

    @Environment(\.auth0Theme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var code = ""
    /// Hides a rejection once the user retypes; the next rejection shows again.
    @State private var isRejectionHidden = false
    /// **Copy key** says "Copied" for a moment after it copied.
    @State private var isKeyCopied = false
    @State private var resetCopied: Task<Void, Never>?

    private var copy: TotpEnrollmentMessages { messages.totpEnrollment }

    /// Under the boxes: the wrong code, or the lost connection while it was checked.
    private var problem: String? {
        MfaCodeProblem(requestError: model.requestError, isCodeRejected: model.isCodeRejected,
                       isRejectionHidden: isRejectionHidden)?
            .text(noConnection: copy.noConnection, invalidCode: copy.invalidCode)
    }

    /// The key and the QR code leave the screen while the app isn't active, so the app switcher and screen recordings
    /// never capture them (the password field does the same).
    private var isHiddenFromSnapshots: Bool { scenePhase != .active }

    var body: some View {
        content
            // The three steps are one sheet, so VoiceOver is told when the heading changes under it.
            .onChangeCompat(of: model.step) { _ in
                AccessibilityNotification.ScreenChanged().post()
            }
    }

    @ViewBuilder private var content: some View {
        if let key = model.key {
            switch model.step {
            case .scan: scanSheet(key)
            case .key: keySheet(key)
            case .code: codeSheet
            }
        } else {
            retrySheet
        }
    }

    // MARK: 1 · The QR code

    private func scanSheet(_ key: TotpEnrollmentKey) -> some View {
        Auth0BottomSheet(title: Text(copy.title), subtitle: Text(copy.scanQRSubtitle), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            VStack(spacing: theme.spacing.lg) {
                qrCode(for: key)
                // A link with no secret has no key to type in.
                if key.secret != nil {
                    linkButton(copy.cantScan) { model.showKey() }
                }
            }
            .frame(maxWidth: .infinity)
            .privacySensitive()
            .opacity(isHiddenFromSnapshots ? 0 : 1)
            // Room above the code and below the link, as in the design, so the code isn't pressed against the words.
            .padding(.vertical, theme.spacing.xl)
        }, footer: {
            MfaPrimaryButton(copy.continueButton) { model.proceed() }
        })
    }

    /// Dark on white, whatever the theme: scanners read dark on light, and the white edge is the quiet zone around
    /// the code (on a dark sheet it shows as a plain square, never a rounded card).
    /// VoiceOver users have the key on the next sheet, so the picture is hidden from it.
    @ViewBuilder private func qrCode(for key: TotpEnrollmentKey) -> some View {
        if let image = QRCodeImage.make(from: key.uri, foreground: .black, background: .white) {
            image
                .resizable()
                .interpolation(.none)
                .frame(width: theme.sizes.qrCode, height: theme.sizes.qrCode)
                // Square, with only the quiet zone scanners need: on a white sheet it is just the code.
                .padding(theme.spacing.xs)
                .background(Color.white)
                .accessibilityHidden(true)
        }
    }

    // MARK: 2 · The key

    @ViewBuilder private func keySheet(_ key: TotpEnrollmentKey) -> some View {
        if let secret = key.secret {
            Auth0BottomSheet(title: Text(copy.title), subtitle: Text(copy.copyCodeSubtitle),
                             closeLabel: Text(copy.close),
                             onClose: { model.switchFactor() }, content: {
                VStack(alignment: .leading, spacing: theme.spacing.md) {
                    MfaCopyField(label: copy.setupKey, value: secret, copiedTitle: copy.copied,
                                 copyLabel: copy.copyKeyLabel)
                    MfaSecondaryButton(isKeyCopied ? copy.copied : copy.copyKey) { copyKey(secret) }
                    linkButton(copy.scanInstead) { model.showScan() }
                }
                .privacySensitive()
                .opacity(isHiddenFromSnapshots ? 0 : 1)
                // The group sits in the middle of the sheet: the same room above and below it.
                .padding(.vertical, theme.spacing.xl)
            }, footer: {
                MfaPrimaryButton(copy.continueButton) { model.proceed() }
            })
            .onDisappear {
                resetCopied?.cancel()
                isKeyCopied = false
            }
        } else {
            scanSheet(key)
        }
    }

    /// A text action that reads as a link: smaller than the buttons, underlined, centred.
    private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .auth0TextStyle(theme.typography.helper)
                .underline()
                .foregroundStyle(theme.colors.text.bold)
                .frame(maxWidth: .infinity, minHeight: theme.sizes.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func copyKey(_ secret: String) {
        SecretPasteboard.copy(secret)
        // The label is for the eyes: VoiceOver is told instead.
        AccessibilityNotification.Announcement(copy.copied).post()
        isKeyCopied = true
        resetCopied?.cancel()
        resetCopied = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            isKeyCopied = false
        }
    }

    // MARK: 3 · The first code

    private var codeSheet: some View {
        Auth0BottomSheet(title: Text(copy.codeTitle), subtitle: Text(copy.codeSubtitle), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            VStack(alignment: .leading, spacing: 0) {
                MfaFieldLabel(copy.fieldLabel)
                MfaCodeField(code: $code, digitCount: model.codeLength, isError: problem != nil,
                             isEnabled: !model.isBusy)
                if let problem {
                    MfaInlineError(problem)
                        .padding(.top, theme.spacing.xs)
                }
            }
            .padding(.top, theme.spacing.sm)
            .announcing(problem)
        }, footer: {
            // The loader is on the button that was tapped, as on every other screen of the flow.
            MfaPrimaryButton(copy.continueButton, isLoading: model.isBusy,
                             isEnabled: isCodeComplete, action: submit)
        })
        .onChangeCompat(of: code) { typed in
            let digits = MfaCodeDigits.only(typed)
            if digits != typed { code = digits }
        }
        .mfaTracksRejection(of: code, isRejected: model.isCodeRejected, isHidden: $isRejectionHidden)
    }

    /// All the digits, and nothing else: what the machine accepts.
    private var isCodeComplete: Bool { MfaCodeDigits.isComplete(code, length: model.codeLength) }

    private func submit() {
        guard !model.isBusy, isCodeComplete else { return }
        model.submit(code)
    }

    // MARK: The key never came

    /// The connection dropped before the key came: nothing is lost, and the button asks again.
    private var retrySheet: some View {
        Auth0BottomSheet(title: Text(copy.title), subtitle: Text(copy.scanQRSubtitle), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            let network = messages.errors.network
            MfaInlineError("\(network.title) \(network.description)")
                .padding(.top, theme.spacing.sm)
        }, footer: {
            MfaPrimaryButton(copy.tryAgain, isLoading: model.isBusy, action: { model.retry() })
        })
    }
}

#if DEBUG
private let previewKey = TotpEnrollmentKey(
    uri: "otpauth://totp/Acme:ada@example.com?secret=X6w2w9WsoiYHNB&issuer=Acme",
    secret: "X6w2w9-Wsoi-YHNB", issuer: "Acme", accountName: "ada@example.com")

private struct TotpEnrollmentSheetPreview: View {
    let model: TotpEnrollmentModel

    var body: some View {
        Color.gray.opacity(0.2)
            .ignoresSafeArea()
            .auth0BottomSheet(isPresented: .constant(true), isDismissLocked: model.isBusy, size: .adaptive) {
                MfaTotpEnrollmentSheet(model: model, messages: .default)
            }
    }
}

#Preview("1 · QR code") { TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(key: previewKey)) }
#Preview("1 · QR code – dark") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(key: previewKey)).preferredColorScheme(.dark)
}
#Preview("2 · Key") { TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .key, key: previewKey)) }
#Preview("2 · Key – dark") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .key, key: previewKey)).preferredColorScheme(.dark)
}
#Preview("3 · Code") { TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .code, key: previewKey)) }
#Preview("3 · Code – checking") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .code, key: previewKey, isBusy: true))
}
#Preview("3 · Code – wrong") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .code, key: previewKey, isCodeRejected: true))
}
#Preview("3 · Code – no connection") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .code, key: previewKey, requestError: .network))
}
#Preview("3 · Code – dark") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(step: .code, key: previewKey)).preferredColorScheme(.dark)
}
#Preview("No key – no connection") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(requestError: .network))
}
#Preview("1 · QR code – largest text") {
    TotpEnrollmentSheetPreview(model: TotpEnrollmentModel(key: previewKey))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
