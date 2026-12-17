import Foundation

// The part of the login coordinator for "Continue with Passkey" on the first screen: a fresh challenge, the system
// sheet, then the server's answer. It never changes screen unless the user is signed in or the tenant asks for more.

/// What the first screen's passkey button shows.
struct PasskeySignIn: Equatable {
    /// The server offers a passkey and the app can show the system sheet.
    var isAvailable = false
    /// The sheet is up, or the passkey is being checked. Only the passkey button spins.
    var isInProgress = false
}

extension LoginOption {
    var isPasskey: Bool {
        if case .passkey = self { return true }
        return false
    }
}

extension LoginFlowCoordinator {

    /// A cancel changes nothing, not even an error already on screen. A failure is shown under the button, and the
    /// user can try again or sign in another way. When the server no longer offers a passkey, the button goes.
    func usePasskey() async {
        guard let passkeyAuthorizer, passkey.isAvailable, !isSubmitting,
              step == .collectOTPIdentifier(primaryChannel) else { return }
        isSubmitting = true
        passkey.isInProgress = true
        isPasskeyCancelled = false
        defer {
            isSubmitting = false
            passkey.isInProgress = false
        }
        // An additional step left with Back may still have a request on the same client, and the SDK allows one at a
        // time: wait for it. If it completed the sign-in (an approval being stored), there is nothing left to do.
        await endAdditionalStep()
        guard step == .collectOTPIdentifier(primaryChannel) else { return }
        let shown = inputError
        inputError = nil
        do {
            switch try await signIn(with: passkeyAuthorizer) {
            case .authenticated?:
                step = .authenticated
            case let .additionalStepRequired(context)?:
                startAdditionalStep(context)
            case nil:
                inputError = shown
            }
        } catch let failure as AuthFailure {
            if failure == .passkeyUnavailable { passkey.isAvailable = false }
            inputError = failure
        } catch let error as CredentialsNotSavedError {
            // The passkey was accepted and the sign-in closed, so Try again starts a fresh one.
            fail(error, returningTo: .collectOTPIdentifier(primaryChannel))
        } catch {
            // The server refused or ended the sign-in, or a new one couldn't be opened: Try again starts over.
            fail(error, returningTo: nil)
        }
    }

    /// A fresh challenge, the sheet, then the server's answer; `nil` when the user closed the sheet or the login went
    /// away. Once the passkey is sent, the sign-in completes as a code's or a password's does.
    private func signIn(with sheet: PasskeyAuthorizing) async throws -> AuthProgress? {
        let challenge = try await interactor.passkeyChallenge()
        // The login went away while the challenge was fetched: show no sheet over nothing.
        if isPasskeyCancelled { return nil }
        guard let challenge else { throw AuthFailure.passkeyUnavailable }
        switch await sheet.assertion(for: challenge) {
        // ...or while the sheet was answering: send nothing, so nobody is signed in.
        case let .assertion(assertion): return isPasskeyCancelled ? nil : try await interactor.verifyPasskey(assertion)
        case .cancelled: return nil
        case .failed: throw AuthFailure.passkeyFailed
        }
    }

    /// The login is going away: close the sheet if it's up, and remember, so what is still running (the challenge on
    /// the network, or an answer on its way back) shows and sends nothing.
    func cancelPasskey() {
        isPasskeyCancelled = true
        passkeyAuthorizer?.cancel()
    }
}
