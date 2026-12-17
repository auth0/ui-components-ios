import Foundation

// The part of the sign-up coordinator for a passkey created instead of a password, on its own screen: the system sheet
// creates it from the server's offer, and the account is created with it. The screen follows a connection that collects
// no password, or "Continue without password" when the password is optional: one credential per account, never both,
// and never in place of a required password. Each offer is answered once: after the server's answer the next passkey
// answers the offer that answer holds, and after no answer (a lost connection) the offer is gone, since the server may
// have spent it.

extension SignupFlowCoordinator {

    /// The last step's actions: a password, a passkey, or neither.
    func finish(with event: SignupEvent) async {
        switch event {
        case .createPasskey: await request { screen in try await self.createPasskey(from: screen) }
        case .continueWithoutPasskey: await request { screen in try await self.continueWithoutPasskey(from: screen) }
        case .submitPassword, .continueWithoutPassword:
            await request { screen in try await self.submitPassword(event.password, from: screen) }
        // Not the last step's: `send` routes them elsewhere. Named, so a new event can't land here unseen.
        case .start, .restart, .submitIdentifier, .submitForm, .submitCode, .resend, .chooseDelivery, .retry:
            return
        }
    }

    /// "Create a passkey" (or "Try again"). A sheet the user closed, or one that couldn't run, says so, and the next
    /// tap shows it again; a passkey the server didn't take is answered by its next offer. Closing the sheet gets the
    /// failure's words and **Try again** on purpose: Figma "M8 Passkey factor" leads both "Passkey creation fails or is
    /// cancelled" to the same retry state.
    func createPasskey(from screen: SignupStep) async throws -> SignupStep {
        guard let sheet = passkeyAuthorizer, case let .createPasskey(current) = screen,
              let challenge = current.passkey else { return screen }
        let passkey: PasskeyRegistration
        switch await sheet.registration(for: challenge) {
        case .cancelled, .failed:
            throw SignupFailure.passkeyNotCreated
        case let .registration(created):
            passkey = created
        }
        // The screen went away while the sheet was up: nobody is waiting for an account.
        try Task.checkCancellation()
        do {
            guard let menu = try await interactor.confirm(passkey: passkey) else { return .authenticated }
            // The server didn't accept it. Its answer holds the offer to answer next, or none.
            lastMenu = menu
            return try offering(menu.passkey, on: current)
        } catch SignupFailure.passkeyUnavailable {
            // No answer: the server may have spent the challenge, and even created the account. It's never answered
            // again, from this screen or from the password screen it may return to.
            //
            // Also where a screen that went away mid-request ends up, since its cancelled request arrives as a network
            // error. The step is still returned (not a cancellation), on purpose: a screen that comes back must show
            // the passkey gone, never offer the spent challenge again. Nothing is marked pending, unlike a password's
            // account: no passkey is ever resent, and "Continue without a passkey" gets the server's own answer.
            lastMenu = lastMenu?.withoutPasskey()
            return try offering(nil, on: current)
        } catch let refusal as SignupRefusal {
            // The server answered on a new session: its menu, and its offer, are the ones to answer from now on.
            lastMenu = refusal.menu
            switch refusal.failure {
            case .passwordRequired:
                // The server wants a password after all, not a passkey.
                return askForRequiredPassword(after: current)
            case .rejectedByAction:
                // An Action refused the account: its word, and the answer's offer to try again with (or none).
                let next = try offering(refusal.menu.passkey, on: current)
                inputError = refusal.failure
                return next
            default:
                throw refusal.failure
            }
        } catch let more as SignupAdditionalStepRequired {
            // The account exists with its passkey; the tenant asks for more before it signs the user in.
            return startAdditionalStep(more.context)
        }
    }

    /// "Continue without a passkey": the account is created with no passkey and no password.
    func continueWithoutPasskey(from screen: SignupStep) async throws -> SignupStep {
        guard case let .createPasskey(current) = screen, !current.isRequired else { return screen }
        do {
            return try await createAccount()
        } catch SignupFailure.passwordRequired {
            return askForRequiredPassword(after: current)
        } catch let failure as SignupFailure where failure.isRejectedByAction {
            // An Action refused the account: its word, and the passkey the answer offers, which replaces the last one.
            var next = current
            next.passkey = lastMenu?.passkey
            inputError = failure
            return .createPasskey(next)
        }
    }

    /// The server wants a password after all: its screen, required now, with the server's word under the field.
    private func askForRequiredPassword(after current: SignupPasskeyStep) -> SignupStep {
        passwordNowRequired = true
        inputError = .passwordRequired
        let step = current.afterPassword?.requiringPassword()
            ?? SignupPasswordStep(rules: SignupPasswordRules(isRequired: true), account: current.account)
        passwordStep = step
        return .collectPassword(step)
    }

    /// The screen is going away: close the sheet if it's up. Its request is cancelled with the screen's, so a passkey
    /// the sheet still returns isn't sent.
    func cancelPasskey() {
        passkeyAuthorizer?.cancel()
    }

    /// The passkey screen, answering `offer` from now on, and saying why the last passkey didn't create the account:
    /// "try again" while there is an offer, "continue without one" when there's none. A passkey the account can't do
    /// without, left without an offer, ends the sign-up.
    private func offering(_ offer: SignupPasskeyChallenge?, on current: SignupPasskeyStep) throws -> SignupStep {
        if offer == nil, current.isRequired { throw SignupFailure.ended }
        var next = current
        next.passkey = offer
        inputError = offer == nil ? .passkeyUnavailable : .passkeyNotCreated
        return .createPasskey(next)
    }
}
