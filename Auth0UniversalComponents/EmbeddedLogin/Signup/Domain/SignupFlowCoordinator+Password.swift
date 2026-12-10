import Foundation

// The part of the sign-up coordinator for a connection that collects a password: it is asked for once every identifier
// is verified, on its own screen, and sent when the account is created. A passkey is never offered next to it: one
// credential per account. When the password is optional and the connection offers a passkey, "Continue without
// password" leads to the passkey screen (`+Passkey.swift`) instead of creating the account.

extension SignupFlowCoordinator {

    /// Every required identifier is verified. The account is created at once, unless the connection collects a
    /// password: then the password screen comes first, built from the rules the server sent with the confirmation. A
    /// connection that collects none but offers a passkey asks for that instead.
    func confirmOrAskForPassword(after menu: SignupMenu) async throws -> SignupStep {
        lastMenu = menu
        // The server already said this account needs a password, with no rules to show: asking again would only send
        // the same request for the same answer.
        if menu.password == nil, passwordNowRequired {
            return passwordStep.map(SignupStep.collectPassword) ?? showPassword(SignupPasswordRules(isRequired: true))
        }
        if var rules = menu.password {
            // The confirmation doesn't say whether the password is required: the first answer does, or the server's
            // word after one was left out.
            if roles.password == .required || passwordNowRequired { rules.isRequired = true }
            return showPassword(rules)
        }
        if roles.passkey == .required, menu.passkey == nil {
            // The account needs a passkey, and none this device can create is offered.
            return .unavailable
        }
        if menu.passkey != nil {
            return .createPasskey(SignupPasskeyStep(passkey: menu.passkey, account: accountIdentifier,
                                                    isRequired: roles.passkey == .required))
        }
        do {
            return try await createAccount()
        } catch SignupFailure.passwordRequired {
            // The server listed no password, but wants one: ask for it, with no rules to show.
            passwordNowRequired = true
            return showPassword(SignupPasswordRules(isRequired: true))
        }
    }

    /// Create account, with what was typed, or "Continue without password" (`nil`). A rejected password, or one the
    /// account turns out to need, comes back to the password screen with the server's word; any other failure goes on
    /// as for every request.
    func submitPassword(_ password: String?, from screen: SignupStep) async throws -> SignupStep {
        guard case let .collectPassword(current) = screen else { return screen }
        return try await submitPassword(password, to: current)
    }

    /// "Try again" after a lost connection while the account was being created: the same request again, with the same
    /// password, which is kept only for this.
    func createAccountAgain() async throws -> SignupStep {
        guard let passwordStep else { return try await createAccount() }
        return try await submitPassword(pendingPassword, to: passwordStep, resending: true)
    }

    /// Back from the password or passkey screen: the form with the verified identifiers read-only (or, with one
    /// identifier, its entry), and the screen kept for Continue to return to when nothing changed. What was typed for
    /// the password is gone.
    func returnFromLastStep(_ current: SignupStep, account: SignupIdentifierValue) {
        pendingPassword = nil
        leftStep = current
        step = hasSeveralIdentifiers ? formStep() : .collectIdentifier(account.kind)
    }

    /// Continue on the entry of a one-identifier sign-up after Back from the password screen. The same value goes
    /// straight back to it, with nothing sent. Another one needs a new sign-up, since the code verified for the old one
    /// is spent: it is opened here, and `nil` lets the caller send the new value on it.
    func continueFromEntry(afterPasswordWith value: SignupIdentifierValue) async throws -> SignupStep? {
        guard !hasSeveralIdentifiers, let left = leftStep, let account = left.lastStepAccount else { return nil }
        if SignupForm.changes(from: [account], to: [value], verified: []).isEmpty {
            leftStep = nil
            return left
        }
        _ = try await interactor.open()
        // Nothing of the old sign-up carries over to the new one.
        roles = interactor.roles
        lastMenu = nil
        verified = []
        lastVerified = nil
        leftStep = nil
        passwordStep = nil
        passwordNowRequired = false
        return nil
    }

    /// `password` is `nil` when the connection collects none, or the user went on without an optional one.
    func createAccount(password: String? = nil) async throws -> SignupStep {
        // A screen that was dismissed while the request ran gets no account, and the app no credentials.
        try Task.checkCancellation()
        accountPending = true
        pendingPassword = password
        do {
            try await interactor.confirm(password: password)
        } catch let failure as SignupFailure where !failure.endsSignup {
            // The server answered, and wants a different password: nothing is pending any more.
            accountPending = false
            pendingPassword = nil
            throw failure
        }
        accountPending = false
        pendingPassword = nil
        return .authenticated
    }

    // MARK: Private

    private func showPassword(_ rules: SignupPasswordRules) -> SignupStep {
        let step = SignupPasswordStep(rules: rules, account: accountIdentifier)
        passwordStep = step
        return .collectPassword(step)
    }

    /// `resending` sends what was sent before, as it was: a password the user may no longer leave out, or none.
    private func submitPassword(_ password: String?, to current: SignupPasswordStep,
                                resending: Bool = false) async throws -> SignupStep {
        // An empty password is none: the server reads it so, and it must never go out as a password.
        let password = password?.isEmpty == true ? nil : password
        // A required password is never left out by the user: the screen doesn't offer to.
        if password == nil, current.isRequired, !resending { return .collectPassword(current) }
        // Left out, with a passkey on offer: the passkey screen comes next, and Back returns here. A passkey the
        // account can't do without, and none to create, leaves no way to finish.
        if password == nil, !resending {
            let isRequired = roles.passkey == .required
            if let offer = lastMenu?.passkey {
                return .createPasskey(SignupPasskeyStep(passkey: offer, account: current.account,
                                                        isRequired: isRequired, afterPassword: current))
            }
            if isRequired { return .unavailable }
        }
        do {
            return try await createAccount(password: password)
        } catch SignupFailure.passwordNotAccepted where password != nil {
            // The connection collects no password after all: the same confirmation once more, without it. A second
            // refusal ends the sign-up.
            return try await submitPassword(nil, to: current, resending: true)
        } catch SignupFailure.passwordRequired {
            passwordNowRequired = true
            let required = current.requiringPassword()
            passwordStep = required
            inputError = .passwordRequired
            return .collectPassword(required)
        } catch SignupFailure.invalidPassword {
            inputError = .invalidPassword
            return .collectPassword(current)
        }
    }

    /// Who the account is for: the first identifier verified (required ones come first), else the one entered.
    var accountIdentifier: SignupIdentifierValue {
        sent.first { verified.contains($0.kind) } ?? entered ?? SignupIdentifierValue(kind: enteredKind, value: "")
    }
}

extension SignupStep {
    /// Who the account is for, on the last step (the password or the passkey); `nil` on any other.
    var lastStepAccount: SignupIdentifierValue? {
        switch self {
        case let .collectPassword(step): return step.account
        case let .createPasskey(step): return step.account
        default: return nil
        }
    }
}

extension SignupEvent {
    /// What Create account sends; `nil` for "Continue without password", and for every other event.
    var password: String? {
        if case let .submitPassword(password) = self { return password }
        return nil
    }
}
