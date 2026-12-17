import Combine
import Foundation

/// Drives a sign-up: `SignupEvent`s in, `SignupStep`s out. UI-agnostic. The server's menu decides each next screen,
/// never a fixed order, so a second identifier is a new kind and its screens, not a change here. The part for more
/// than one identifier is in `SignupFlowCoordinator+Form.swift`, the password at the end in `+Password.swift`, and the
/// passkey that can replace it in `+Passkey.swift`.
@MainActor
// swiftlint:disable:next type_body_length
final class SignupFlowCoordinator: ObservableObject {

    /// Set here and by the extensions (the form, the password), nowhere else. Once the sign-up has ended (the account
    /// is created, or only "Start over" is left), what the user typed is wiped.
    @Published var step: SignupStep = .loading {
        didSet {
            if case .failed = step { failureCount += 1 }
            if step.endsSignup { wipe() }
        }
    }
    /// How many failure screens there have been, so a failure that follows another is a new screen to the user, even
    /// when it says the same.
    @Published private(set) var failureCount = 0
    /// A recoverable failure, shown inline on the current input screen. Set here and by the extensions.
    @Published var inputError: SignupFailure?
    /// True while a request is in flight. The screen stays as it is, with progress in its button. Blocks re-entry
    /// and Back.
    @Published private(set) var isSubmitting = false
    /// Set when a code is accepted and another screen follows (the other identifier's, or the password's), for that
    /// screen to say so; never when the code creates the account at once ("Account created" comes first). The rule is
    /// `SignupVerifiedNotice.after(verifying:leadingTo:)`. Set by `noticingVerified`, and wiped here, nowhere else.
    @Published var verifiedNotice: SignupVerifiedNotice?
    /// What the user last submitted. Pre-fills its screen when they come back to it.
    private(set) var entered: SignupIdentifierValue?
    /// The kind of what the user last submitted; the email's until they have submitted anything.
    var enteredKind: SignupIdentifierKind { entered?.kind ?? .email }

    enum BackOutcome { case movedBack, exitFlow, ignored }

    let interactor: SignupInteracting
    /// The system passkey sheet; `nil` when the app hasn't set up passkeys. Read by `+Passkey`.
    let passkeyAuthorizer: PasskeyAuthorizing?
    /// Runs what the tenant asks for after the account is created; `nil` ends the sign-up there. Read by
    /// `+AdditionalStep`.
    let additionalStepProvider: AdditionalStepProviding?
    /// Runs while `step == .additionalStep`. Kept after it ends until the request it had in flight is over.
    @Published var additionalStep: AdditionalStepSession?
    /// Where "Try again" returns to; `nil` opens the sign-up again.
    private var retryStep: SignupStep?
    /// The SDK allows one request at a time, and `.start` runs again whenever the screen reappears.
    private var isOpening = false
    private var hasStarted = false
    /// The last code is verified and the account isn't created yet: a lost connection leaves the sign-up here, so
    /// "Try again" creates it without asking for the code again. Set by `createAccount(password:)` only.
    var accountPending = false

    // The password the connection collects at the end. Read and written by `+Password`.
    /// The password screen last shown, for "Try again" and Back to return to.
    var passwordStep: SignupPasswordStep?
    /// The password sent with the account request, kept only while that request is pending, so "Try again" can send it
    /// again after a lost connection: the SDK keeps none. Never shown, logged or stored.
    var pendingPassword: String?
    /// The server said the account needs a password after one was left out: the password screen is required from then
    /// on, whatever the first answer said.
    var passwordNowRequired = false

    // A sign-up with more than one identifier. Unused (and empty) for one. Read and written by the extension for it.
    var roles = SignupRoles(required: [])
    /// Typed on the form and not sent yet, in the order they are sent.
    var held: [SignupIdentifierValue] = []
    /// What the server has been sent, to send only what an Edit changed.
    var sent: [SignupIdentifierValue] = []
    /// The kinds whose code was accepted. Read-only on the form, and never shown or sent again.
    var verified: Set<SignupIdentifierKind> = []
    /// What the form held when it was last submitted, to fill it again.
    var typed: [SignupIdentifierValue] = []
    /// The server's latest menu, for the plan after a verified code.
    var lastMenu: SignupMenu?
    /// The code or delivery screen that Edit or Back left, for Continue to return to when nothing changed.
    var leftStep: SignupStep?
    /// A code is verified and what follows it isn't done: a lost connection leaves the sign-up here, so "Try again"
    /// goes on from the verified code instead of asking for it again.
    var planPending = false
    /// The kind whose code was accepted last, for the notice on the screen that follows it.
    var lastVerified: SignupIdentifierKind?
    var hasSeveralIdentifiers: Bool { roles.all.count > 1 }

    init(interactor: SignupInteracting, passkeyAuthorizer: PasskeyAuthorizing? = nil,
         additionalStep: AdditionalStepProviding? = nil) {
        self.interactor = interactor
        self.passkeyAuthorizer = passkeyAuthorizer
        self.additionalStepProvider = additionalStep
    }

    func send(_ event: SignupEvent) async {
        switch event {
        case .start: if !hasStarted { await open() }
        case .restart: await open()
        case let .submitIdentifier(value):
            await request { screen in try await self.identifyAndSendCode(value, from: screen) }
        case let .submitForm(values):
            await request { screen in try await self.submitForm(values, from: screen) }
        case let .submitCode(code): await request { screen in try await self.verify(code, from: screen) }
        case .resend: await request { screen in try await self.resend(from: screen) }
        case let .chooseDelivery(way): await request { screen in try await self.sendCode(via: way, from: screen) }
        case .submitPassword, .continueWithoutPassword, .createPasskey, .continueWithoutPasskey:
            await finish(with: event)
        case .retry: await retry()
        }
    }

    /// Edit and Back on the code screen, the one that asks how to get it, and the password or passkey screen return to
    /// the entry
    /// (the form, with more than one identifier), with what was typed. Anywhere else leaves the flow: a verified
    /// identifier can't be changed, so there is nothing to go back to, and what was typed is wiped.
    @discardableResult
    func goBack() -> BackOutcome {
        if isSubmitting { return .ignored }
        inputError = nil
        switch step {
        case let .collectCode(code):
            returnToEntry(of: code.identifier.kind)
            return .movedBack
        case let .chooseDelivery(choice):
            returnToEntry(of: choice.identifier.kind)
            return .movedBack
        case let .collectPassword(passwordStep):
            returnFromLastStep(.collectPassword(passwordStep), account: passwordStep.account)
            return .movedBack
        case .additionalStep:
            // The account exists: there is nothing to go back to. The step is told it was left, and ends the
            // sign-up when it reports the cancel. One that is over, or storing an approved sign-in, is left alone.
            guard let additionalStep, !additionalStep.isFinished else {
                self.additionalStep?.cancel()
                wipe()
                return .exitFlow
            }
            additionalStep.cancel()
            return .ignored
        case let .createPasskey(passkeyStep):
            if let password = passkeyStep.afterPassword {
                // Back to the optional password it followed, as it was left.
                step = .collectPassword(passwordStep ?? password)
            } else {
                returnFromLastStep(.createPasskey(passkeyStep), account: passkeyStep.account)
            }
            return .movedBack
        default:
            wipe()
            return .exitFlow
        }
    }

    // MARK: Steps

    /// Forgets what the user typed and what the server was told. What the sign-up asks for (`roles`) stays until it is
    /// opened again, since a screen that is still up needs it.
    private func wipe() {
        entered = nil
        retryStep = nil
        accountPending = false
        planPending = false
        lastVerified = nil
        verifiedNotice = nil
        held = []
        sent = []
        verified = []
        typed = []
        lastMenu = nil
        leftStep = nil
        passwordStep = nil
        pendingPassword = nil
        passwordNowRequired = false
    }

    private func open() async {
        guard !isSubmitting, !isOpening else { return }
        isOpening = true
        hasStarted = true
        defer { isOpening = false }
        await endAdditionalStep()
        inputError = nil
        wipe()
        roles = SignupRoles(required: [])
        step = .loading
        do {
            let menu = try await interactor.open()
            roles = interactor.roles
            if hasSeveralIdentifiers {
                step = openForm(after: menu)
            } else {
                step = try await advance(after: menu)
            }
        } catch where Task.isCancelled {
            // The screen went away while it opened: the next appearance opens it again.
            hasStarted = false
        } catch is SignupUnavailable {
            step = .unavailable
        } catch let failure as SignupFailure {
            step = .failed(message: failure.message(for: enteredKind), canRetry: false)
        } catch Auth0EmbeddedAuthError.discoveryConnectionMissing {
            // No connection was given: opening again can't change that.
            step = .failed(message: Auth0EmbeddedAuthError.discoveryConnectionMissing.text ?? Self.somethingWentWrong,
                           canRetry: false)
        } catch {
            fail(error, returningTo: nil)
        }
    }

    /// The code is sent as soon as the identifier is accepted. A number that takes both a text and a call asks first
    /// how the user wants it.
    func identifyAndSendCode(_ value: SignupIdentifierValue, from screen: SignupStep) async throws -> SignupStep {
        switch screen {
        case .collectIdentifier:
            if let back = try await continueFromEntry(afterPasswordWith: value) { return back }
            return try await identifyAndSendCode(value)
        case .collectForm: return try await identifyAndSendCode(value)
        default: return screen
        }
    }

    func identifyAndSendCode(_ value: SignupIdentifierValue) async throws -> SignupStep {
        entered = value
        let menu: SignupMenu
        do {
            menu = try await interactor.identify(value)
        } catch let failure as SignupFailure {
            serverAnswered(about: value.kind)
            throw failure
        }
        serverAnswered(about: value.kind)
        guard let challenge = menu.challenge, let delivery = challenge.firstDelivery else {
            throw SignupFailure.codeNotSent
        }
        // What the server now has is recorded once the code is on its way, so a retry that finds it lost still
        // has the value to send.
        if challenge.deliveries.count > 1 {
            didSend(value, menu: menu)
            return .chooseDelivery(SignupDeliveryStep(identifier: value, challenge: challenge))
        }
        try await interactor.sendCode(challenge, via: delivery)
        didSend(value, menu: menu)
        return .collectCode(codeStep(for: value, challenge: challenge, delivery: delivery))
    }

    /// Continue on the screen that asks how to get the code.
    private func sendCode(via way: CodeDelivery, from screen: SignupStep) async throws -> SignupStep {
        guard case let .chooseDelivery(choice) = screen, choice.challenge.deliveries.contains(way) else {
            return screen
        }
        try await interactor.sendCode(choice.challenge, via: way)
        return .collectCode(codeStep(for: choice.identifier, challenge: choice.challenge, delivery: way))
    }

    private func verify(_ code: String, from screen: SignupStep) async throws -> SignupStep {
        guard case let .collectCode(current) = screen, !current.isExpired else { return screen }
        switch try await interactor.verify(code: code) {
        case .authenticated: return .authenticated
        case let .next(menu):
            guard hasSeveralIdentifiers else {
                verified = [current.identifier.kind]
                lastVerified = current.identifier.kind
                return noticingVerified(try await advance(after: menu))
            }
            verified.insert(current.identifier.kind)
            lastVerified = current.identifier.kind
            lastMenu = menu
            planPending = true
            return noticingVerified(try await continueAfterVerifiedCode())
        }
    }

    /// A new code, the way the last one went. A code that timed out ended the server's sign-up with it, so the new
    /// one starts it over for the same identifier first.
    private func resend(from screen: SignupStep) async throws -> SignupStep {
        guard case let .collectCode(code) = screen else { return screen }
        let delivery = code.delivery
        var challenge = code.challenge
        if code.isExpired {
            // The menu no longer describes the server: it is opened again, and may not come back.
            lastMenu = nil
                _ = try await interactor.open()
            guard let fresh = try await interactor.identify(code.identifier).challenge else {
                throw SignupFailure.codeNotSent
            }
            challenge = fresh
        }
        try await interactor.sendCode(challenge, via: delivery)
        return .collectCode(codeStep(for: code.identifier, challenge: challenge, delivery: delivery))
    }

    /// One rule for every menu: the account is created (or its password asked for) once every required identifier is
    /// verified, or something is still to be entered.
    private func advance(after menu: SignupMenu) async throws -> SignupStep {
        if menu.canConfirm { return try await confirmOrAskForPassword(after: menu) }
        if let kind = menu.askedFor.first { return .collectIdentifier(kind) }
        return .failed(message: Self.somethingWentWrong, canRetry: false)
    }

    // MARK: Requests

    /// Runs one request for the screen the user is on. A failure they can fix stays on that screen; one that ends the
    /// sign-up, or any other, goes full screen. "Try again" runs the request again for the screen it failed on
    /// (`origin`), which is no longer the one showing: that is the screen the work is given, and the one a lost
    /// connection returns to.
    func request(for origin: SignupStep? = nil, _ work: (SignupStep) async throws -> SignupStep) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        inputError = nil
        let screen = step
        let source = origin ?? screen
        do {
            step = try await work(source)
        } catch where error is CancellationError || Task.isCancelled {
            // The screen is gone (a cancelled request can also arrive as a transport error): nothing is left to show.
            // But a code the server accepted, or an account being created, isn't undone: "Try again" goes on from
            // there, as after a lost connection.
            if planPending || accountPending { fail(CancellationError(), returningTo: source) }
        } catch let failure as SignupFailure {
            let kind = enteredKind
            // With another identifier verified, starting the sign-up over would lose it: only "Start over" helps.
            if case let .collectCode(code) = screen, failure == .codeExpired, code.identifier.kind.recoversExpiredCode,
               verified.isEmpty {
                // The screen stays: its buttons send a new code.
                step = .collectCode(code.expired())
                inputError = failure
            } else if failure.endsSignup || (failure.isRejectedByAction && !screen.canRetryCredentials) {
                // A screen that can send a new code was handled above: here only "Start over" is left. So is it when
                // an Action refuses the account after the last code, with no password or passkey screen to go back to:
                // the code is spent, and typing it again can only fail.
                let message = failure == .codeExpired
                    ? SignupFailure.codeExpiredMessage(recovering: false) : failure.message(for: kind)
                step = .failed(message: message, canRetry: false)
            } else {
                inputError = failure
            }
        } catch let error as CredentialsNotSavedError {
            // The code was used and the sign-in closed: only a new one helps.
            step = .failed(message: error.text ?? Self.somethingWentWrong, canRetry: false)
        } catch {
            fail(error, returningTo: source)
        }
    }

    private func fail(_ error: Error, returningTo screen: SignupStep?) {
        retryStep = screen
        step = .failed(message: Auth0Text.of(error) ?? Self.somethingWentWrong, canRetry: true)
    }

    private func retry() async {
        guard !isSubmitting, case .failed(_, true) = step else { return }
        if accountPending {
            await retryAccount()
        } else if planPending {
            retryStep = nil
            step = .loading
            await request { _ in self.noticingVerified(try await self.continueAfterVerifiedCode()) }
        } else if let retryStep {
            self.retryStep = nil
            // The form comes back with what was typed, not as it was when the request started.
            if case .collectForm = retryStep { step = formStep() } else { step = retryStep }
        } else {
            await open()
        }
    }

    /// Read when a failure happens, in the language in use then.
    static var somethingWentWrong: Auth0Text { .signup.failure.somethingWentWrong }
    /// After the additional step ends without a sign-in: the account exists, so signing up again with the same
    /// identifier can't work.
    static var accountCreatedNotSignedIn: Auth0Text { .signup.failure.accountCreatedNotSignedIn }
}

private extension SignupFlowCoordinator {
    /// The account request again, for the screen it was sent from: a refusal is answered there, and a second lost
    /// connection returns to it too, not to the loading screen the retry shows meanwhile.
    func retryAccount() async {
        let origin = retryStep
        retryStep = nil
        step = .loading
        await request(for: origin) { screen in try await self.createAccountAgain(from: screen) }
    }
}
