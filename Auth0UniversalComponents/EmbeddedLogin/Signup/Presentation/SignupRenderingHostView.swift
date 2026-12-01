import SwiftUI

/// Renders the coordinator's step, animates screen changes and owns the nav bar. The entry, code, delivery and error
/// screens are the login's own (`LoginIdentifierScreen`, `LoginCodeScreen`, `LoginCodeDeliveryScreen` and
/// `LoginErrorScreen`), with sign-up's words.
struct SignupRenderingHostView: View {
    @StateObject private var coordinator: SignupFlowCoordinator
    @Environment(\.auth0Theme) private var theme
    @Environment(\.embeddedEntry) private var entry
    @Environment(\.dismiss) private var dismiss

    /// Held locally so screen changes can be committed inside `withAnimation`.
    @State private var displayed: SignupStep = .loading
    /// Names `displayed`, and changes only for another screen: a failure after a failure counts as one.
    @State private var displayedIdentity = ""
    /// Asks the headings to take VoiceOver's focus, once the new screen is up.
    @State private var headingFocusRequest = 0
    @State private var announcement: Task<Void, Never>?
    /// How long the heading focus and the announcements wait after a screen change. It outlasts the screen transition
    /// animation: until the new screen is up there is no heading to move to, and an announcement posted earlier is
    /// dropped.
    private static let headingFocusDelay: Duration = .milliseconds(500)
    /// "Email verified" and the like, over whichever screen follows: the toast is the host's, so it stays through the
    /// screen change.
    @State private var toast: Auth0ToastMessage?
    /// The coordinator's verified notice last shown, so each is shown once.
    @State private var shownNotice: UUID?
    /// The requests the screen started, to cancel if it goes away before they end.
    @State private var requests = RequestTasks()
    @State private var transition = ScreenTransition()
    private let motion = ScreenMotion()

    /// Set when sign-up was opened from the login: the entry screen then offers "Log in", and Back from it returns
    /// there instead of leaving the flow.
    private let backToLogin: (() -> Void)?

    /// `interactor` is built once, with the coordinator: a parent re-rendering doesn't build another.
    init(interactor: @autoclosure @escaping () -> any SignupInteracting, backToLogin: (() -> Void)? = nil) {
        _coordinator = StateObject(wrappedValue: SignupFlowCoordinator(interactor: interactor()))
        self.backToLogin = backToLogin
    }

    var body: some View {
        ZStack {
            theme.colors.background.layerBase.ignoresSafeArea()
            screen(for: displayed)
                .environment(\.screenHeadingFocusRequest, headingFocusRequest)
                .id(displayedIdentity)
                .transition(transition.transition)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(HorizontalClip())
        .safeAreaInset(edge: .top, spacing: 0) {
            LoginNavigationBar(title: "Sign up", isBackEnabled: !coordinator.isSubmitting, onBack: handleBack)
        }
        .auth0Toast($toast)
        .systemNavigationBarHidden()
        .task { await coordinator.send(.start) }
        .onAppear {
            displayed = coordinator.step
            displayedIdentity = coordinator.step.screenIdentity(failures: coordinator.failureCount)
            transition.start(at: displayed.depth)
        }
        .onDisappear {
            requests.cancelAll()
            announcement?.cancel()
        }
        .onChangeCompat(of: coordinator.step) { syncDisplay(to: $0) }
        // A failure that says what the last one said is still a new screen.
        .onChangeCompat(of: coordinator.failureCount) { _ in syncDisplay(to: coordinator.step) }
    }

    // MARK: Screens

    @ViewBuilder
    private func screen(for step: SignupStep) -> some View {
        switch step {
        case .loading:
            LoginLoadingScreen()

        case let .collectIdentifier(kind):
            identifierScreen(kind)

        case let .collectForm(form):
            formScreen(form)

        case let .chooseDelivery(choice):
            let skip = skipOffer(for: choice.identifier.kind, when: choice.canSkip)
            LoginCodeDeliveryScreen(sentTo: choice.challenge.sentTo ?? choice.identifier.value,
                                    ways: choice.challenge.deliveries, isLoading: coordinator.isSubmitting,
                                    errorMessage: coordinator.inputError?.message(for: choice.identifier.kind),
                                    onEdit: handleBack, onContinue: { send(.chooseDelivery($0)) },
                                    skipTitle: skip?.title, onSkip: skip?.action, skipHint: skip?.hint)

        case let .collectCode(code):
            let skip = skipOffer(for: code.identifier.kind, when: code.canSkip)
            LoginCodeScreen(title: code.identifier.kind.codeTitle, subtitle: code.subtitle, subtitleLineLimit: nil,
                            fieldLabel: code.identifier.kind.codeFieldLabel, isLoading: coordinator.isSubmitting,
                            errorMessage: coordinator.inputError?.message(for: code.identifier.kind),
                            isCodeExpired: code.isExpired, onVerify: { send(.submitCode($0)) },
                            onEdit: handleBack, onResend: { send(.resend) }, resendTitle: code.delivery.resendTitle,
                            onSkip: skip?.action, skipHint: skip?.hint)

        case .authenticated:
            LoginSuccessScreen()

        case .unavailable:
            LoginErrorScreen(message: "This app can't create accounts right now.", title: "Sign-up isn't available",
                             retryTitle: "Go back") { leaveFlow() }

        case let .failed(message, canRetry):
            LoginErrorScreen(message: message, title: "Sign-up couldn't be completed.",
                             retryTitle: canRetry ? "Try again" : "Start over",
                             onRetry: { send(canRetry ? .retry : .restart) },
                             secondaryTitle: coordinator.bypassKind.map { "Continue without the \($0.fullNoun)" },
                             onSecondary: coordinator.bypassKind == nil ? nil : { send(.skip) },
                             isSecondaryLoading: coordinator.isSubmitting)
        }
    }

    /// "Skip for now" on a code or delivery screen: its words, its action, and what VoiceOver adds after them.
    private struct SkipOffer {
        let title = "Skip for now"
        let action: () -> Void
        let hint: String
    }

    /// The skip action for `kind`'s screen, or `nil` when it can't be skipped.
    private func skipOffer(for kind: SignupIdentifierKind, when canSkip: Bool) -> SkipOffer? {
        canSkip ? SkipOffer(action: { send(.skip) }, hint: kind.skipHint) : nil
    }

    /// The login's own entry screen for the kind's field, with sign-up's words.
    private func identifierScreen(_ kind: SignupIdentifierKind) -> some View {
        LoginIdentifierScreen(channel: kind.channel, alternatives: [],
                              prefill: coordinator.entered.flatMap { $0.kind == kind ? $0.loginIdentifier : nil },
                              isLoading: coordinator.isSubmitting,
                              errorMessage: coordinator.inputError?.message(for: kind),
                              title: entry.messages.signUpTitle, accountLink: backToLogin == nil ? nil : .logIn,
                              onAccountLink: { backToLogin?() },
                              onContinue: {
                                  send(.submitIdentifier(SignupIdentifierValue(kind: kind, value: $0.value)))
                              })
    }

    /// The form for a sign-up with more than one identifier. Continue sends what the form holds; an optional field
    /// left empty is not in it.
    private func formScreen(_ form: SignupFormStep) -> some View {
        SignupFormScreen(fields: form.fields.map { field in
                             SignupFormField(kind: field.kind, isRequired: field.isRequired, initialValue: field.value,
                                             isLocked: field.isLocked,
                                             errorMessage: formError(for: field)?.message(for: field.kind))
                         },
                         isLoading: coordinator.isSubmitting,
                         onSkip: form.skipKind == nil ? nil : { send(.skip) },
                         skipHint: form.skipKind?.skipHint, onSubmit: { send(.submitForm($0)) })
    }

    /// A failure of the value just sent, or the server's word on one that was sent for the user.
    private func formError(for field: SignupFormStep.Field) -> SignupFailure? {
        coordinator.entered?.kind == field.kind ? coordinator.inputError ?? field.error : field.error
    }

    // MARK: Transitions

    /// A new screen animates as push or pop; a change inside the same screen updates in place (keeps focus).
    private func syncDisplay(to target: SignupStep) {
        let identity = target.screenIdentity(failures: coordinator.failureCount)
        guard identity != displayedIdentity else {
            displayed = target
            return
        }
        transition.move(to: target.depth)
        withAnimation(motion.animation) {
            displayed = target
            displayedIdentity = identity
        }
        announceScreenChange(to: target, alsoSaying: showVerifiedToast())
    }

    /// Shows the coordinator's verified notice, if it is a new one, over the screen that comes in. Returns its words
    /// when they are to be read after that screen's heading instead of by the toast, so they are heard once, and
    /// neither cuts the other off.
    private func showVerifiedToast() -> String? {
        guard let notice = coordinator.verifiedNotice, notice.id != shownNotice else { return nil }
        shownNotice = notice.id
        let text = notice.kind.verifiedToast
        var message = Auth0ToastMessage(text)
        message.isAnnounced = !Self.announcesAfterHeading
        toast = message
        return Self.announcesAfterHeading ? text : nil
    }

    /// Moves VoiceOver to the new screen's heading, and then reads what the heading doesn't say. Both wait for the new
    /// screen to be on the screen, since until then there is no heading to move to, and an announcement made before
    /// it is often dropped. Without this, VoiceOver stays on a control that is gone, or lands on Back.
    private func announceScreenChange(to step: SignupStep, alsoSaying extra: String? = nil) {
        announcement?.cancel()
        announcement = Task {
            try? await Task.sleep(for: Self.headingFocusDelay)
            guard !Task.isCancelled else { return }
            headingFocusRequest += 1
            for spoken in [extra, step.spokenAfterHeading].compactMap({ $0 }) { Self.announce(spoken) }
        }
    }

    /// Whether `announce` reaches VoiceOver on this platform. Where it doesn't, a toast announces itself.
    private static var announcesAfterHeading: Bool {
        #if canImport(UIKit)
        return true
        #else
        return false
        #endif
    }

    /// Queued behind what VoiceOver is saying (the heading it just moved to), instead of cutting it off.
    private static func announce(_ text: String) {
        #if canImport(UIKit)
        let queued = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
        UIAccessibility.post(notification: .announcement, argument: queued)
        #endif
    }

    // MARK: Navigation

    private func handleBack() {
        switch coordinator.goBack() {
        case .exitFlow: leaveFlow()
        case .movedBack, .ignored: break
        }
    }

    /// Back to the login when sign-up was opened from it, else out of the flow.
    private func leaveFlow() {
        if let backToLogin { backToLogin() } else { dismiss() }
    }

    private func send(_ event: SignupEvent) {
        requests.run { [coordinator] in await coordinator.send(event) }
    }
}

/// The requests a screen started and that haven't ended, so they can be cancelled when it goes away: a request that
/// outlives its screen would still hand the app credentials.
@MainActor
private final class RequestTasks {
    private var tasks: [UUID: Task<Void, Never>] = [:]

    func run(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        tasks[id] = Task { [weak self] in
            await work()
            self?.tasks[id] = nil
        }
    }

    func cancelAll() {
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
    }
}

extension SignupStep {
    /// Names the screen, ignoring what it carries, so a change in its payload doesn't transition. A code screen is
    /// named for its identifier, so the second of two code screens is a new screen: the first one's digits, cooldown
    /// and focus don't carry over, and VoiceOver is told.
    var identity: String {
        switch self {
        case .loading: return "loading"
        case let .collectIdentifier(kind): return "identifier.\(kind)"
        case .collectForm: return "form"
        case let .collectCode(code): return "code.\(code.identifier.kind)"
        case .chooseDelivery: return "delivery"
        case .authenticated: return "authenticated"
        case .unavailable: return "unavailable"
        case .failed: return "failed"
        }
    }

    /// `identity`, with the count of failures for a failure screen, so one that follows another (the same words, again)
    /// is a new screen.
    func screenIdentity(failures: Int) -> String {
        if case .failed = self { return "\(identity).\(failures)" }
        return identity
    }

    /// Compared across a change to pick a push (deeper) or pop (shallower).
    var depth: Int {
        switch self {
        case .loading: return 0
        case .collectIdentifier, .collectForm: return 1
        case .chooseDelivery: return 2
        case .collectCode: return 3
        case .authenticated, .unavailable, .failed: return 4
        }
    }
}
