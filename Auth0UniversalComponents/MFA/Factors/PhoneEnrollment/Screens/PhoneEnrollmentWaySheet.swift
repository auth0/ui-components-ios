import SwiftUI

/// The bottom sheet that asks how the code should reach the phone: a text message or a call, then Continue pinned at
/// the bottom. It is the content of a sheet the host presents over the list, so it draws no screen of its own.
///
/// The words are in `PhoneEnrollmentMessages.WaySheet`. Progress goes on the Continue button (`isLoading`), and the
/// choices and "Edit" are locked while it sends, like the number step.
struct PhoneEnrollmentWaySheet: View {
    let model: PhoneEnrollmentWayModel
    /// The sheet's words, read once: `MfaMessages` builds a factor's defaults on every read, so the body doesn't ask
    /// again.
    private let copy: PhoneEnrollmentMessages.WaySheet

    @Environment(\.auth0Theme) private var theme
    /// What is selected. It starts at the model's `initial` (the last choice, when the user came back with Edit), and
    /// stays the user's while the model changes under it (sending, an error).
    @State private var way: PhoneEnrollmentWay

    init(model: PhoneEnrollmentWayModel, messages: MfaMessages = .default) {
        self.model = model
        copy = messages.phoneEnrollment.way
        _way = State(initialValue: model.initial)
    }

    private var problem: String? { model.problem(in: copy) }

    var body: some View {
        Auth0BottomSheet(title: Text(copy.title), closeLabel: Text(copy.close),
                         onClose: { model.switchFactor() }, content: {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                MfaEditableLine(copy.subtitle(model.number), editTitle: copy.edit,
                                editColor: theme.colors.foreground.linkPrimary, isEditEnabled: !model.isSending,
                                onEdit: { model.edit() })
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    MfaChoiceGroup(question: copy.question, choices: model.ways, title: copy.choiceTitle(for:),
                                   selection: $way, isEnabled: !model.isSending)
                    if let problem { MfaInlineError(problem) }
                }
            }
        }, footer: {
            MfaPrimaryButton(copy.send, isLoading: model.isSending, action: { model.submit(way) })
        })
        .announcing(problem)
    }
}

extension PhoneEnrollmentWayModel {
    /// What went wrong, in words: a limit, or a lost connection. A refused number sends the user back to the number
    /// step, which says so.
    func problem(in copy: PhoneEnrollmentMessages.WaySheet) -> String? {
        switch problem {
        case .tooManyRequests?: return copy.tooManyRequests
        case .invalidNumber?: return nil
        case nil: return requestError == .network ? copy.noConnection : nil
        }
    }
}

#Preview("Way") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(number: "+1 415 555 0123"))
}

#Preview("Way – dark") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(initial: .voice, number: "+1 415 555 0123"))
        .preferredColorScheme(.dark)
}

#Preview("Way – sending") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(number: "+1 415 555 0123", isSending: true))
}

#Preview("Way – sending, dark") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(initial: .voice, number: "+1 415 555 0123",
                                                       isSending: true))
        .preferredColorScheme(.dark)
}

#Preview("Way – no connection") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(number: "+1 415 555 0123", requestError: .network))
}

#Preview("Way – too many requests") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(number: "+1 415 555 0123", problem: .tooManyRequests))
}

#Preview("Way – long number, largest text") {
    PhoneEnrollmentWaySheet(model: PhoneEnrollmentWayModel(number: "+44 20 7946 0958 ext. 1234 5678 9012"))
        .environment(\.dynamicTypeSize, .accessibility3)
}
