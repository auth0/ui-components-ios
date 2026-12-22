import SwiftUI

/// A question and the choices under it, side by side, one under the other once the text is too large for two halves.
/// One is selected; tapping another selects it. The question is the group's VoiceOver label, so it is not read twice.
struct LoginChoiceGroup<Choice: Hashable>: View {
    let question: String
    let choices: [Choice]
    /// What each choice says on its button.
    let title: (Choice) -> String
    @Binding var selection: Choice
    /// Off while a request on the screen runs: the choices are dimmed and ignore taps.
    let isEnabled: Bool

    @Environment(\.auth0Theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(question: String, choices: [Choice], title: @escaping (Choice) -> String, selection: Binding<Choice>,
         isEnabled: Bool = true) {
        self.question = question
        self.choices = choices
        self.title = title
        self._selection = selection
        self.isEnabled = isEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LoginFieldLabel(question)
                .accessibilityHidden(true)
            let layout = Self.stacksVertically(at: dynamicTypeSize)
                ? AnyLayout(VStackLayout(spacing: theme.spacing.sm))
                : AnyLayout(HStackLayout(spacing: theme.spacing.md))
            layout {
                ForEach(choices, id: \.self) { choice in
                    LoginChoiceButton(title(choice), isSelected: choice == selection, isEnabled: isEnabled) {
                        selection = choice
                    }
                }
            }
            .padding(.horizontal, theme.spacing.xxs)
            // The buttons are one group under the question, so VoiceOver says what is being chosen.
            .accessibilityElement(children: .contain)
            .accessibilityLabel(question)
        }
    }
}

extension LoginChoiceGroup {
    /// Side by side, one under the other once the text is too large for two halves.
    static func stacksVertically(at size: DynamicTypeSize) -> Bool { size.isAccessibilitySize }
}

#Preview("Choices") {
    @Previewable @State var selection = "Text message"
    LoginChoiceGroup(question: "How do you want to receive the code?", choices: ["Text message", "Voice call"],
                     title: { $0 }, selection: $selection)
        .padding()
}
