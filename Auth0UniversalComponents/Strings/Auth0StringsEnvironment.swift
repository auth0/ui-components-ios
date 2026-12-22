import SwiftUI

private struct Auth0StringsKey: EnvironmentKey {
    static let defaultValue = Auth0Strings.default
}

extension EnvironmentValues {
    /// Where the Embedded screens take their words from. A screen reads it in its `body`
    /// (`strings(.login.code.title)`),
    /// so a change re-renders it in the new language.
    public var auth0Strings: Auth0Strings {
        get { self[Auth0StringsKey.self] }
        set { self[Auth0StringsKey.self] = newValue }
    }
}

/// Puts the strings in the environment. A forced language also becomes the locale (dates, numbers) and, for a
/// right-to-left language such as Arabic, the layout direction.
private struct Auth0StringsModifier: ViewModifier {
    let strings: Auth0Strings

    @Environment(\.layoutDirection) private var inheritedDirection

    func body(content: Content) -> some View {
        content
            .environment(\.auth0Strings, strings)
            .environment(\.locale, strings.language.map { Locale(identifier: $0) } ?? .autoupdatingCurrent)
            .environment(\.layoutDirection, layoutDirection)
    }

    /// The forced language's direction; without one, what the app already has (the system's).
    private var layoutDirection: LayoutDirection {
        guard strings.language != nil else { return inheritedDirection }
        return strings.layoutIsRightToLeft ? .rightToLeft : .leftToRight
    }
}

extension View {
    /// Sets where the Embedded sign-in, sign-up and verification screens in this view take their words from, and the
    /// language. Changing the value while they are on screen re-renders them in the new language, with no restart.
    ///
    /// Without it the screens use the user's language and the SDK's English.
    ///
    /// - Parameter strings: The app's table and the language to use.
    public func auth0Strings(_ strings: Auth0Strings) -> some View {
        modifier(Auth0StringsModifier(strings: strings))
    }
}
