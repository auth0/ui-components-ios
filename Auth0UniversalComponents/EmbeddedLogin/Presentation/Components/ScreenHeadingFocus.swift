import SwiftUI

// How a flow moves VoiceOver to the heading of the screen that just came up. The host counts requests; a heading takes
// the focus when the count changes. A heading belongs to one screen, so only the new screen's answers.

private struct ScreenHeadingFocusRequestKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {
    /// Changes whenever the host wants VoiceOver on the heading of the screen it shows. Nothing reads it but headings.
    var screenHeadingFocusRequest: Int {
        get { self[ScreenHeadingFocusRequestKey.self] }
        set { self[ScreenHeadingFocusRequestKey.self] = newValue }
    }
}

private struct ScreenHeadingFocus: ViewModifier {
    @Environment(\.screenHeadingFocusRequest) private var request
    @AccessibilityFocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($isFocused)
            .onChangeCompat(of: request) { _ in isFocused = true }
    }
}

extension View {
    /// Lets the host move VoiceOver to this heading when its screen comes up. Does nothing under a host that doesn't.
    func screenHeadingFocus() -> some View {
        modifier(ScreenHeadingFocus())
    }
}
