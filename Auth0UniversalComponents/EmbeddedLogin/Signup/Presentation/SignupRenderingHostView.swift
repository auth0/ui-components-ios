import SwiftUI

/// Renders the coordinator's step, animates screen changes and owns the nav bar. The entry, code, delivery and error
/// screens are the login's own (`LoginIdentifierScreen`, `LoginCodeScreen`, `LoginCodeDeliveryScreen` and
/// `LoginErrorScreen`), with sign-up's words; the form for more than one identifier is `SignupFormScreen`.
struct SignupRenderingHostView: View {
    @StateObject private var coordinator: SignupFlowCoordinator
    @Environment(\.auth0Theme) private var theme
    @Environment(\.embeddedEntry) private var entry
    @Environment(\.dismiss) private var dismiss
    /// Read in `body` so a change of language builds the screens again: their default words are read when they are
    /// made.
    @Environment(\.auth0Strings) private var strings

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
    /// screen change. It is not announced by the toast itself: the host reads it once, after the heading.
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
    /// `passkeyAuthorizer` is the system passkey sheet, or `nil` when the app hasn't set up passkeys.
    init(interactor: @autoclosure @escaping () -> any SignupInteracting,
         passkeyAuthorizer: @autoclosure @escaping () -> PasskeyAuthorizing? = nil,
         additionalStep: AdditionalStepProviding? = nil,
         backToLogin: (() -> Void)? = nil) {
        _coordinator = StateObject(wrappedValue: SignupFlowCoordinator(interactor: interactor(),
                                                                       passkeyAuthorizer: passkeyAuthorizer(),
                                                                       additionalStep: additionalStep))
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
            LoginNavigationBar(title: strings(.signup.navigationTitle), isBackEnabled: !coordinator.isSubmitting,
                               onBack: handleBack)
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
            coordinator.cancelPasskey()
            coordinator.cancelAdditionalStep()
            requests.cancelAll()
            announcement?.cancel()
        }
        .onChangeCompat(of: coordinator.step) { syncDisplay(to: $0) }
        // A failure that says what the last one said is still a new screen.
        .onChangeCompat(of: coordinator.failureCount) { _ in syncDisplay(to: coordinator.step) }
    }

    // MARK: Screens

    @ViewBuilder
    // swiftlint:disable:next cyclomatic_complexity
    private func screen(for step: SignupStep) -> some View {
        switch step {
        case .loading:
            LoginLoadingScreen()

        case let .collectIdentifier(kind):
            identifierScreen(kind)

        case let .collectForm(form):
            formScreen(form)

        case let .chooseDelivery(choice):
            LoginCodeDeliveryScreen(sentTo: choice.challenge.sentTo ?? choice.identifier.value,
                                    ways: choice.challenge.deliveries, isLoading: coordinator.isSubmitting,
                                    errorMessage: coordinator.inputError?.message(for: choice.identifier.kind),
                                    onEdit: handleBack, onContinue: { send(.chooseDelivery($0)) })

        case let .collectCode(code):
            LoginCodeScreen(title: code.identifier.kind.codeTitle, subtitle: code.subtitle, subtitleLineLimit: nil,
                            fieldLabel: code.identifier.kind.codeFieldLabel, isLoading: coordinator.isSubmitting,
                            errorMessage: code.message(failure: coordinator.inputError),
                            isCodeExpired: code.isExpired, onVerify: { send(.submitCode($0)) },
                            onEdit: handleBack, onResend: { send(.resend) }, resendTitle: code.delivery.resendTitle)

        case let .collectPassword(passwordStep):
            let failure = coordinator.inputError
            let message = failure?.message(for: passwordStep.account.kind)
            SignupPasswordScreen(rules: passwordStep.rules, account: passwordStep.account.value,
                                 isLoading: coordinator.isSubmitting,
                                 errorMessage: failure?.isAboutThePassword == true ? message : nil,
                                 accountErrorMessage: failure?.isAboutThePassword == false ? message : nil,
                                 discardsPassword: failure?.discardsTypedPassword == true,
                                 onCreateAccount: { send(.submitPassword($0)) },
                                 onContinueWithoutPassword: { send(.continueWithoutPassword) })

        case let .createPasskey(passkeyStep):
            SignupPasskeyScreen(account: passkeyStep.account.value, offersPasskey: passkeyStep.passkey != nil,
                                canSkip: !passkeyStep.isRequired, isLoading: coordinator.isSubmitting,
                                errorMessage: coordinator.inputError?.message(for: passkeyStep.account.kind),
                                onCreatePasskey: { send(.createPasskey) },
                                onContinueWithoutPasskey: { send(.continueWithoutPasskey) })

        case .additionalStep:
            if let view = coordinator.additionalStep?.view { view } else { LoginLoadingScreen() }

        case .authenticated:
            LoginSuccessScreen()

        case .unavailable:
            LoginErrorScreen(message: strings(.signup.unavailable.message), title: strings(.signup.unavailable.title),
                             retryTitle: strings(.signup.unavailable.goBack)) { leaveFlow() }

        case let .failed(message, canRetry):
            LoginErrorScreen(message: message, title: strings(.signup.failed.title),
                             retryTitle: canRetry ? strings(.signup.failed.tryAgain)
                                 : strings(.signup.failed.startOver),
                             onRetry: { send(canRetry ? .retry : .restart) })
        }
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
                         isLoading: coordinator.isSubmitting, onSubmit: { send(.submitForm($0)) })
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
        announceScreenChange(to: target, alsoSaying: showVerifiedToast(over: target))
    }

    /// Shows the coordinator's verified notice, if it is a new one, over the screen that comes in. Returns its words
    /// when they are to be read after that screen's heading instead of by the toast, so they are heard once, and
    /// neither cuts the other off.
    private func showVerifiedToast(over target: SignupStep) -> String? {
        // A screen that ends the sign-up says nothing of a code: "Account created" is the app's, and comes first.
        guard !target.endsSignup, let notice = coordinator.verifiedNotice, notice.id != shownNotice else { return nil }
        shownNotice = notice.id
        let text = notice.kind.verifiedToast
        var message = Auth0ToastMessage(text)
        message.isAnnounced = false
        toast = message
        return strings(text)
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
            // Queued behind the heading it just moved to, instead of cutting it off.
            for spoken in [extra, step.spokenAfterHeading(strings)].compactMap({ $0 }) {
                ScreenReaderAnnouncer.announce(spoken, queued: true)
            }
        }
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
        case .collectPassword: return "password"
        case .createPasskey: return "passkey"
        case .chooseDelivery: return "delivery"
        case .additionalStep: return "additionalStep"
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
        case .collectPassword, .createPasskey: return 4
        case .additionalStep, .authenticated, .unavailable, .failed: return 5
        }
    }
}
