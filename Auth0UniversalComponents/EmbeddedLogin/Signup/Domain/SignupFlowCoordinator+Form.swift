import Foundation

// The part of the sign-up coordinator for more than one identifier: the form, what is held and what the server has.

extension SignupFlowCoordinator {

    /// The first screen of a sign-up with more than one identifier: the form, unless the server offers nothing.
    func openForm(after menu: SignupMenu) -> SignupStep {
        if SignupPlan.next(menu: menu, held: []) == .stuck {
            return .failed(message: Self.somethingWentWrong, canRetry: false)
        }
        lastMenu = menu
        return formStep()
    }

    /// The form with what was typed, and the verified kinds read-only. `error` is the server's word on one value.
    /// `keepingSkip` is the skip a form already offered, kept while the next request runs so the button doesn't move.
    func formStep(error: (kind: SignupIdentifierKind, failure: SignupFailure)? = nil,
                  keepingSkip: SignupIdentifierKind? = nil) -> SignupStep {
        let fields = SignupIdentifierKind.allCases.filter(roles.all.contains).map { kind in
            let value = typed.first { $0.kind == kind } ?? sent.first { $0.kind == kind }
            return SignupFormStep.Field(kind: kind, isRequired: roles.required.contains(kind),
                                        value: value?.value ?? "", isLocked: verified.contains(kind),
                                        error: error?.kind == kind ? error?.failure : nil)
        }
        let skipKind = error.flatMap { canSkip($0.kind) ? $0.kind : nil } ?? keepingSkip
        return .collectForm(SignupFormStep(fields: fields, skipKind: skipKind))
    }

    /// Edit and Back from a code or delivery screen: the form, to change what was typed. The screen is kept for
    /// Continue to return to when nothing it waits on changed. Without more than one identifier, the entry.
    func returnToEntry(of kind: SignupIdentifierKind) {
        guard hasSeveralIdentifiers else { step = .collectIdentifier(kind); return }
        leftStep = step
        step = formStep()
    }

    /// Continue on the form. The first value that isn't verified is sent, unless the server already has it as it is:
    /// sending it again would cancel its own code, so the screen it was left from comes back. What follows it is held
    /// until its turn.
    func submitForm(_ values: [SignupIdentifierValue], from screen: SignupStep) async throws -> SignupStep {
        guard case .collectForm = screen else { return screen }
        let queue = SignupForm.queue(values, roles: roles)
        typed = queue
        // The server's last word on a field is cleared, so a new one shows. The skip it offered stays until it answers.
        var offeredSkip: SignupIdentifierKind?
        if case let .collectForm(form) = screen { offeredSkip = form.skipKind }
        step = formStep(keepingSkip: offeredSkip)
        let pending = queue.filter { !verified.contains($0.kind) }
        // A value that left the form is no longer the server's to wait on.
        let stillOnTheForm = Set(queue.map(\.kind))
        sent.removeAll { !verified.contains($0.kind) && !stillOnTheForm.contains($0.kind) }
        held = Array(pending.dropFirst())
        if let first = pending.first {
            if SignupForm.changes(from: sent, to: [first], verified: verified).isEmpty, let leftStep {
                self.leftStep = nil
                return leftStep
            }
            let left = leftStep
            leftStep = nil
            do {
                return try await identifyAndSendCode(first, from: screen)
            } catch {
                // A lost connection leaves the code the user still holds: entering it unchanged returns to it. An
                // answer from the server doesn't: `serverAnswered` forgot the value, since the new one cancelled it.
                if sent.contains(where: { $0.kind == first.kind }) { leftStep = left }
                if let failure = error as? SignupFailure, !failure.endsSignup, failure != .invalidCode {
                    // The server turned the value down: the form comes back with its word, and with the way out of it.
                    return formStep(error: (first.kind, failure))
                }
                throw error
            }
        }
        leftStep = nil; planPending = true
        return try await continueAfterVerifiedCode()
    }

    /// What follows a verified code, decided by the server's menu and what is held. Not run after an identify: the
    /// menu then still lists the other identifier next to the code on its way.
    func continueAfterVerifiedCode() async throws -> SignupStep {
        guard let menu = lastMenu else { return .failed(message: Self.somethingWentWrong, canRetry: false) }
        switch SignupPlan.next(menu: menu, held: held) {
        case .confirm:
            planPending = false; return try await createAccount()
        case let .identify(value):
            do {
                let next = try await identifyAndSendCode(value)
                planPending = false; return next
            } catch let failure as SignupFailure where !failure.endsSignup {
                // The server turned the value down, and the user can fix it on the form.
                planPending = false; return formStep(error: (value.kind, failure))
            }
        case let .ask(kind):
            planPending = false; return .collectIdentifier(kind)
        case .stuck:
            planPending = false; return .failed(message: Self.somethingWentWrong, canRetry: false)
        }
    }

    /// `next`, the step a verified code led to. When it is another identifier's screen, it says the code was accepted.
    /// The account created at once, or the form back to fix a value, says nothing.
    func noticingVerified(_ next: SignupStep) -> SignupStep {
        let nextKind: SignupIdentifierKind?
        switch next {
        case let .chooseDelivery(choice): nextKind = choice.identifier.kind
        case let .collectCode(code): nextKind = code.identifier.kind
        case let .collectIdentifier(kind): nextKind = kind
        default: nextKind = nil
        }
        if let kind = lastVerified, let nextKind, nextKind != kind {
            verifiedNotice = SignupVerifiedNotice(kind: kind)
        }
        return next
    }

    /// Records what the server now has, and the menu it answered with.
    func didSend(_ value: SignupIdentifierValue, menu: SignupMenu) {
        guard hasSeveralIdentifiers else { return }
        sent.removeAll { $0.kind == value.kind }
        sent.append(value)
        held.removeAll { $0.kind == value.kind }
        lastMenu = menu
    }

    /// The server answered an identify for `kind`, with a code or a rejection. The code it had sent for what was there
    /// before is cancelled, so that value is forgotten and the screen that waited on it is dropped: the next Continue
    /// sends again, even with the old value typed back. A request that never arrived changes nothing, so it doesn't
    /// come here.
    func serverAnswered(about kind: SignupIdentifierKind) {
        guard hasSeveralIdentifiers else { return }
        sent.removeAll { $0.kind == kind }
        leftStep = nil
    }

    /// A code screen. The account can be created without this identifier when it is optional and the server offers to.
    func codeStep(for identifier: SignupIdentifierValue, challenge: SignupChallenge,
                  delivery: CodeDelivery) -> SignupCodeStep {
        var code = SignupCodeStep(identifier: identifier, challenge: challenge, delivery: delivery)
        code.canSkip = canSkip(identifier.kind)
        return code
    }

    /// An optional identifier, with every required one verified and the server offering to create the account.
    func canSkip(_ kind: SignupIdentifierKind) -> Bool {
        hasSeveralIdentifiers && roles.optional.contains(kind) && roles.required.allSatisfy(verified.contains)
            && lastMenu?.canConfirm == true
    }

    /// Skip for now on a code or delivery screen, on the form that shows what the server turned down for an optional
    /// identifier, or the way out of a failure on one: the account is created, and the server leaves the identifier
    /// out.
    func skipCode(from screen: SignupStep, bypassing: Bool) async throws -> SignupStep {
        switch screen {
        case let .collectCode(code) where canSkip(code.identifier.kind): break
        case let .chooseDelivery(choice) where canSkip(choice.identifier.kind): break
        case let .collectForm(form) where form.skipKind.map(canSkip) == true: break
        case .failed(_, canRetry: true) where bypassing && entered.map({ canSkip($0.kind) }) == true: break
        default: return screen
        }
        planPending = false
        return try await createAccount()
    }
}
