import Foundation

// The part of the sign-up coordinator that hands over when the tenant asks for more once the account is created: it
// starts the additional step, waits for it to finish, and ends the sign-up with "Start over" when it is cancelled. The
// account exists by then, so there is no screen of the sign-up to go back to.

extension SignupFlowCoordinator {

    /// The step to show while it runs. With nothing to run it, the sign-up ends: sending the confirmation again would
    /// get the same answer.
    func startAdditionalStep(_ context: AdditionalStepContext) -> SignupStep {
        guard let additionalStepProvider else { return .failed(message: Self.somethingWentWrong, canRetry: false) }
        let session = additionalStepProvider.makeSession(context: context, delegate: self)
        additionalStep = session
        session.start()
        return .additionalStep
    }

    /// Ends the additional step, if it is still going, and waits for a request still in flight: the SDK allows one at a
    /// time, and a reply that arrives after it ended is dropped.
    func endAdditionalStep() async {
        guard let additionalStep else { return }
        await additionalStep.cancelAndWait()
        self.additionalStep = nil
    }

    /// The screen went away: the step is told, and stops what it was doing.
    func cancelAdditionalStep() {
        additionalStep?.cancel()
    }
}

extension SignupFlowCoordinator: AdditionalStepDelegate {
    func additionalStepDidFinish(_ result: AdditionalStepResult) {
        switch result {
        case .completed:
            step = .authenticated
        case .cancelled, .unavailable:
            // The account was created and the user isn't signed in: only a new sign-up, or signing in, is left.
            step = .failed(message: Self.somethingWentWrong, canRetry: false)
        case .failed:
            break                                               // the additional step shows its own error and way out
        }
    }

    func additionalStepRequestedRestart() {
        Task { await send(.restart) }
    }
}
