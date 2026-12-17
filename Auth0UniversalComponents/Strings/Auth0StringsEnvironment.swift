import SwiftUI

private struct Auth0StringsKey: EnvironmentKey {
    static let defaultValue = Auth0Strings.default
}

extension EnvironmentValues {
    /// POC (option C): where the embedded screens take their words from. Read it in a view's `body`
    /// (`strings("login.code.title")`), so changing it re-renders the screen in the new language.
    public var auth0Strings: Auth0Strings {
        get { self[Auth0StringsKey.self] }
        set { self[Auth0StringsKey.self] = newValue }
    }
}

/// Puts the strings in the environment, makes a forced language the locale too, and mirrors them for the words
/// that are read outside a view.
private struct Auth0StringsModifier: ViewModifier {
    let strings: Auth0Strings

    func body(content: Content) -> some View {
        // Set before the children are asked for theirs, so a word read outside a view (the MFA messages, a sign-in
        // error) already speaks the new language when the children re-render. A POC shortcut: it is a write to shared
        // state from `body`, and two embedded views with different languages at once would share it.
        Auth0Strings.setShared(strings)
        return content
            .environment(\.auth0Strings, strings)
            .environment(\.locale, strings.language.map { Locale(identifier: $0) } ?? Locale.autoupdatingCurrent)
    }
}

extension View {
    /// POC (option C): sets where the embedded sign-in, sign-up and verification screens in this view take their words
    /// from. Changing the value at run time re-renders them in the new language, with no restart.
    ///
    /// Without it the screens use the system language and the SDK's English.
    ///
    /// - Parameter strings: The app's table and the language to use.
    public func auth0Strings(_ strings: Auth0Strings) -> some View {
        modifier(Auth0StringsModifier(strings: strings))
    }
}
