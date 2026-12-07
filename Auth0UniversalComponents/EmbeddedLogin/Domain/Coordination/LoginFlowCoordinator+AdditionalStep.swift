import Foundation

// The part of the login coordinator that hands over when the tenant asks for more than the first factor: it starts the
// additional step, waits for it to finish, and comes back to the first screen when it's cancelled.

extension LoginFlowCoordinator {

    func startAdditionalStep(_ context: AdditionalStepContext) {
        guard let additionalStepProvider else {
            step = .additionalStepUnavailable
            return
        }
        let session = additionalStepProvider.makeSession(context: context, delegate: self)
        additionalStep = session
        step = .additionalStep
        session.start()
    }

    /// Ends the additional step, if it is still going, and waits for a request still in flight: the SDK allows one at a
    /// time, and a reply that arrives after it ended is dropped.
    func endAdditionalStep() async {
        guard let additionalStep else { return }
        await additionalStep.cancelAndWait()
        self.additionalStep = nil
    }
}

extension LoginFlowCoordinator: AdditionalStepDelegate {
    func additionalStepDidFinish(_ result: AdditionalStepResult) {
        switch result {
        case .completed:
            step = .authenticated
        case .cancelled:
            step = .collectOTPIdentifier(primaryChannel)        // the first screen; the code is spent
        case let .unavailable(reported):
            // If the app was told it routes the user itself. Otherwise say so rather than leave a spinner.
            if !reported { step = .additionalStepUnavailable }
        case .failed:
            break                                               // the additional step shows its own error and way out
        }
    }

    func additionalStepRequestedRestart() {
        Task { await send(.restart) }
    }
}
