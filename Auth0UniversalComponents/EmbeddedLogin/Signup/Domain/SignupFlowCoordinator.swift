import Combine
import Foundation

/// Drives a sign-up: `SignupEvent`s in, `SignupStep`s out. UI-agnostic. The server's menu decides each next screen,
/// never a fixed order, so a second identifier is a new kind and its screens, not a change here. The part for more
/// than one identifier is in `SignupFlowCoordinator+Form.swift`.
@MainActor
final class SignupFlowCoordinator: ObservableObject {

    /// Set here and by the extension for more than one identifier, nowhere else. Once the sign-up has ended (the
    /// account is created, or only "Start over" is left), what the user typed is wiped.
    @Published var step: SignupStep = .loading {
        didSet {
            if case .failed = step { failureCount += 1 }
            if step.endsSignup { wipe() }
        }
    }
    /// How many failure screens there have been, so a failure that follows another is a new screen to the user, even
    /// when it says the same.
    @Published private(set) var failureCount = 0
    /// A recoverable failure, shown inline on the current input screen.
    @Published private(set) var inputError: SignupFailure?
    /// True while a request is in flight. The screen stays as it is, with progress in its button. Blocks re-entry
    /// and Back.
    @Published private(set) var isSubmitting = false
    /// The failure on screen came with an optional identifier, with the account ready to be created without it: the
    /// screen offers to go on without it, besides trying again. It stays while that request runs, so its button shows
    /// the progress. Never for a failure that ended the sign-up.
    @Published private(set) var canBypassFailure = false
    /// Set when a verified code leads to another identifier's screen, for that screen to say the code was accepted.
    /// Not when the code leads straight to the account, and never with a single identifier. Set by the extension for
    /// more than one identifier, and wiped here, nowhere else.
    @Published var verifiedNotice: SignupVerifiedNotice?
    /// What the user last submitted. Pre-fills its screen when they come back to it.
    private(set) var entered: SignupIdentifierValue?
    /// The kind of what the user last submitted; the email's until they have submitted anything.
    var enteredKind: SignupIdentifierKind { entered?.kind ?? .email }

    enum BackOutcome { case movedBack, exitFlow, ignored }

    private let interactor: SignupInteracting
    /// Where "Try again" returns to; `nil` opens the sign-up again.
    private var retryStep: SignupStep?
    /// The SDK allows one request at a time, and `.start` runs again whenever the screen reappears.
    private var isOpening = false
    private var hasStarted = false
    /// The last code is verified and the account isn't created yet: a lost connection leaves the sign-up here, so
    /// "Try again" creates it without asking for the code again.
    private var accountPending = false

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
    /// The server's latest menu: whether it offers to create the account decides "Skip for now".
    var lastMenu: SignupMenu?
    /// The code or delivery screen that Edit or Back left, for Continue to return to when nothing changed.
    var leftStep: SignupStep?
    /// A code is verified and what follows it isn't done: a lost connection leaves the sign-up here, so "Try again"
    /// goes on from the verified code instead of asking for it again.
    var planPending = false
    /// The kind whose code was accepted last, for the notice on the screen that follows it.
    var lastVerified: SignupIdentifierKind?
    var hasSeveralIdentifiers: Bool { roles.all.count > 1 }

    init(interactor: SignupInteracting) {
        self.interactor = interactor
    }

    func send(_ event: SignupEvent) async {
        switch event {
        case .start: if !hasStarted { await open() }
        case .restart: await open()
        case let .submitIdentifier(value):
            await request { screen in try await self.identifyAndSendCode(value, from: screen) }
        case let .submitForm(values):
            await request { screen in try await self.submitForm(values, from: screen) }
        case .skip:
            let bypass = canBypassFailure
            await request(keepingBypass: bypass) { screen in try await self.skipCode(from: screen, bypassing: bypass) }
        case let .submitCode(code): await request { screen in try await self.verify(code, from: screen) }
        case .resend: await request { screen in try await self.resend(from: screen) }
        case let .chooseDelivery(way): await request { screen in try await self.sendCode(via: way, from: screen) }
        case .retry: await retry()
        }
    }

    /// Edit and Back on the code screen, and on the one that asks how to get it, return to the entry, with what was
    /// typed. Anywhere else leaves the flow: a verified identifier can't be changed, so there is nothing to go back
    /// to, and what was typed is wiped.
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
        default:
            wipe()
            return .exitFlow
        }
    }

    // MARK: Steps

    /// Forgets what the user typed and what the server was told. What the sign-up asks for (`roles`) stays until it is
    /// opened again, since a screen that is still up needs it.
    private func wipe() {
        canBypassFailure = false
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
    }

    private func open() async {
        guard !isSubmitting, !isOpening else { return }
        isOpening = true
        hasStarted = true
        defer { isOpening = false }
        inputError = nil
        wipe()
        roles = SignupRoles(required: [])
        step = .loading
        do {
            let menu = try await interactor.open()
            roles = interactor.roles
            if hasSeveralIdentifiers {
                step = try openForm(after: menu)
            } else {
                step = try await advance(after: menu)
            }
        } catch is SignupUnavailable {
            step = .unavailable
        } catch let failure as SignupFailure {
            step = .failed(message: failure.message(for: enteredKind), canRetry: false)
        } catch Auth0EmbeddedAuthError.discoveryConnectionMissing {
            // No connection was given: opening again can't change that.
            step = .failed(message: Auth0EmbeddedAuthError.discoveryConnectionMissing.errorDescription
                ?? Self.somethingWentWrong, canRetry: false)
        } catch {
            fail(error, returningTo: nil)
        }
    }

    /// The code is sent as soon as the identifier is accepted. A number that takes both a text and a call asks first
    /// how the user wants it.
    func identifyAndSendCode(_ value: SignupIdentifierValue, from screen: SignupStep) async throws -> SignupStep {
        switch screen {
        case .collectIdentifier, .collectForm: return try await identifyAndSendCode(value)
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
            if hasSeveralIdentifiers { didSend(value, menu: menu) }
            var choice = SignupDeliveryStep(identifier: value, challenge: challenge)
            choice.canSkip = canSkip(value.kind)
            return .chooseDelivery(choice)
        }
        try await interactor.sendCode(challenge, via: delivery)
        if hasSeveralIdentifiers { didSend(value, menu: menu) }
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
            guard hasSeveralIdentifiers else { return try await advance(after: menu) }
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

    /// One rule for every menu: the account is created once every required identifier is verified, or something is
    /// still to be entered.
    private func advance(after menu: SignupMenu) async throws -> SignupStep {
        if menu.canConfirm { return try await createAccount() }
        if let kind = menu.askedFor.first { return .collectIdentifier(kind) }
        return .failed(message: Self.somethingWentWrong, canRetry: false)
    }

    func createAccount() async throws -> SignupStep {
        // A screen that was dismissed while the request ran gets no account, and the app no credentials.
        try Task.checkCancellation()
        accountPending = true
        try await interactor.confirm()
        accountPending = false
        return .authenticated
    }

    // MARK: Requests

    /// Runs one request for the screen the user is on. A failure they can fix stays on that screen; one that ends the
    /// sign-up, or any other, goes full screen. `keepingBypass` is for the request that is the bypass: its button stays
    /// on the screen, with the progress, until the request ends.
    private func request(keepingBypass: Bool = false, _ work: (SignupStep) async throws -> SignupStep) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        inputError = nil
        if !keepingBypass { canBypassFailure = false }
        let screen = step
        do {
            step = try await work(screen)
            canBypassFailure = false
        } catch is CancellationError {
            // The screen is gone: nothing is left to show.
            return
        } catch let failure as SignupFailure {
            canBypassFailure = false
            let kind = enteredKind
            // With another identifier verified, starting the sign-up over would lose it: only "Start over" helps.
            if case let .collectCode(code) = screen, failure == .codeExpired, kind.recoversExpiredCode,
               verified.isEmpty {
                // The screen stays: its buttons send a new code.
                step = .collectCode(code.expired())
                inputError = failure
            } else if failure.endsSignup {
                let message = failure == .codeExpired && !verified.isEmpty ? Self.codeExpiredAfterVerifying
                                                                           : failure.message(for: kind)
                step = .failed(message: message, canRetry: false)
            } else {
                inputError = failure
            }
        } catch let error as CredentialsNotSavedError {
            // The code was used and the sign-in closed: only a new one helps.
            canBypassFailure = false
            step = .failed(message: error.errorDescription ?? Self.somethingWentWrong, canRetry: false)
        } catch {
            fail(error, returningTo: screen)
        }
    }

    private func fail(_ error: Error, returningTo screen: SignupStep?) {
        retryStep = screen
        // Only a failure that left the session alive gets here, and creating the account is what's left to try.
        canBypassFailure = !accountPending && entered.map { canSkip($0.kind) } == true
        step = .failed(message: (error as? LocalizedError)?.errorDescription ?? Self.somethingWentWrong, canRetry: true)
    }

    private func retry() async {
        guard case .failed(_, true) = step else { return }
        canBypassFailure = false
        if accountPending {
            retryStep = nil
            step = .loading
            await request { _ in try await self.createAccount() }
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

    static let somethingWentWrong = "Something went wrong. Please try again."
    private static let codeExpiredAfterVerifying = "This code has expired. Please start again."
}
