import Foundation

// The part of the login coordinator for "Continue with passkey" on the first screen: a fresh challenge, the system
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

    /// A cancel changes nothing. A failure is shown under the button, and the user can try again or sign in another
    /// way. When the server no longer offers a passkey, the button goes.
    func usePasskey() async {
        guard let passkeyAuthorizer, passkey.isAvailable, !isSubmitting,
              step == .collectOTPIdentifier(primaryChannel) else { return }
        isSubmitting = true
        passkey.isInProgress = true
        inputError = nil
        defer {
            isSubmitting = false
            passkey.isInProgress = false
        }
        do {
            switch try await signIn(with: passkeyAuthorizer) {
            case .authenticated?:
                step = .authenticated
            case let .additionalStepRequired(context)?:
                startAdditionalStep(context)
            case nil:
                return
            }
        } catch let failure as AuthFailure {
            if failure == .passkeyUnavailable { passkey.isAvailable = false }
            inputError = failure
        } catch let error as CredentialsNotSavedError {
            // The passkey was accepted and the sign-in closed, so Try again starts a fresh one.
            fail(error, returningTo: .collectOTPIdentifier(primaryChannel))
        } catch {
            // The server ended the sign-in: Try again opens a new one.
            fail(error, returningTo: nil)
        }
    }

    /// A fresh challenge, the sheet, then the server's answer; `nil` when the user closed the sheet.
    private func signIn(with sheet: PasskeyAuthorizing) async throws -> AuthProgress? {
        guard let challenge = try await interactor.passkeyChallenge() else { throw AuthFailure.passkeyUnavailable }
        switch await sheet.assertion(for: challenge) {
        case let .assertion(assertion): return try await interactor.verifyPasskey(assertion)
        case .cancelled: return nil
        case .failed: throw AuthFailure.passkeyFailed
        }
    }

    /// The login is going away: close the sheet, so a late answer signs nobody in.
    func cancelPasskey() {
        passkeyAuthorizer?.cancel()
    }
}
