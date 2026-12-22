import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Platform-specific modifiers; each falls back to a working equivalent elsewhere.
extension View {
    /// Hides the system bar and back button so `LoginNavigationBar` can stand in.
    @ViewBuilder
    func systemNavigationBarHidden() -> some View {
        #if os(iOS) || os(visionOS)
        self.navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
        #else
        self.navigationBarBackButtonHidden(true)
        #endif
    }

    func onChangeCompat<V: Equatable>(of value: V, perform action: @escaping (V) -> Void) -> some View {
        onChange(of: value) { _, newValue in action(newValue) }
    }

    /// Email keyboard, no autocorrect or autocapitalization.
    @ViewBuilder
    func emailInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
        #else
        self
        #endif
    }

    /// No autocorrect or autocapitalization, for a code the user copied or wrote down.
    @ViewBuilder
    func secretInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
        #else
        self.autocorrectionDisabled(true)
        #endif
    }

    /// Plain text for a username: no autocorrect or autocapitalization, offered to AutoFill as a username.
    @ViewBuilder
    func usernameInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .textContentType(.username)
        #else
        self.autocorrectionDisabled(true)
        #endif
    }

    /// A password: no autocorrect or autocapitalization, offered to AutoFill as a password.
    @ViewBuilder
    func passwordInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .textContentType(.password)
        #else
        self.autocorrectionDisabled(true)
        #endif
    }

    /// A password being created: no autocorrect or autocapitalization, and AutoFill suggests a strong one and offers to
    /// save it.
    @ViewBuilder
    func newPasswordInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .textContentType(.newPassword)
        #else
        self.autocorrectionDisabled(true)
            .textContentType(.newPassword)
        #endif
    }

    /// A drag on the scroll view dismisses the keyboard. visionOS has no such setting.
    @ViewBuilder
    func scrollDismissesKeyboardInteractively() -> some View {
        #if os(visionOS)
        self
        #else
        self.scrollDismissesKeyboard(.interactively)
        #endif
    }

    /// A scroll view that bounces only when its content is longer than the view.
    func scrollBounceBasedOnSize() -> some View {
        self.scrollBounceBehavior(.basedOnSize)
    }

    /// Runs `action` when the software keyboard has come up.
    @ViewBuilder
    func onKeyboardShown(perform action: @escaping () -> Void) -> some View {
        #if canImport(UIKit)
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in action() }
        #else
        self
        #endif
    }

    /// Has VoiceOver read `message` when it appears, since an error under a field is otherwise silent.
    func announcing(_ message: String?) -> some View {
        onChangeCompat(of: message) { newValue in
            if let newValue { MainActor.assumeIsolated { ScreenReaderAnnouncer.announce(newValue) } }
        }
    }

    /// Has VoiceOver read `message` when it appears, in the language in use.
    func announcing(_ message: Auth0Text?) -> some View {
        modifier(AnnouncingText(message: message))
    }

    /// Phone keypad, offering the user's own number for autofill.
    @ViewBuilder
    func phoneInput() -> some View {
        #if os(iOS) || os(visionOS)
        self.keyboardType(.phonePad)
            .textContentType(.telephoneNumber)
            .autocorrectionDisabled(true)
        #else
        self
        #endif
    }
}

/// Reads the words of `announcing(_:)` in the language of the screen, then announces them as text.
private struct AnnouncingText: ViewModifier {
    let message: Auth0Text?
    @Environment(\.auth0Strings) private var strings

    func body(content: Content) -> some View {
        content.announcing(strings(message))
    }
}
