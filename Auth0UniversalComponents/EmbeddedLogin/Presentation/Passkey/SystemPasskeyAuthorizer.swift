import AuthenticationServices
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Shows the system passkey sheet with `ASAuthorizationController`, to sign in with a passkey or to create one at
/// sign-up: one at a time, answered once, and closed when the login or the sign-up goes away.
@MainActor
final class SystemPasskeyAuthorizer: NSObject, PasskeyAuthorizing {

    typealias ControllerFactory = @MainActor ([ASAuthorizationRequest]) -> ASAuthorizationController

    private let makeController: ControllerFactory
    private let anchor: @MainActor () -> ASPresentationAnchor?
    private var controller: ASAuthorizationController?
    /// Where the sheet's answer goes: the request that showed it reads it once. `nil` when nothing is up.
    private var answer: ((SystemPasskeyAnswer) -> Void)?

    /// `makeController` and `anchor` are replaced in tests.
    init(makeController: @escaping ControllerFactory = { ASAuthorizationController(authorizationRequests: $0) },
         anchor: @escaping @MainActor () -> ASPresentationAnchor? = SystemPasskeyAuthorizer.keyWindow) {
        self.makeController = makeController
        self.anchor = anchor
    }

    func assertion(for challenge: PasskeyChallenge) async -> PasskeyOutcome {
        // As before sign-up shared this: only `cancel()` closes the sign-in sheet, whatever happens to the task.
        await perform(PasskeyAssertionRequestBuilder.request(for: challenge), fallback: .cancelled,
                      closesWhenCancelled: false) { answer in
            switch answer {
            case let .credential(credential): return .reading(credential)
            case let .error(error): return PasskeyAuthorizationErrorMapper.outcome(for: error)
            }
        }
    }

    func registration(for challenge: SignupPasskeyChallenge) async -> PasskeyRegistrationOutcome {
        await perform(PasskeyRegistrationRequestBuilder.request(for: challenge), fallback: .cancelled,
                      closesWhenCancelled: true) { answer in
            switch answer {
            case let .credential(credential): return .reading(credential)
            case let .error(error):
                return PasskeyAuthorizationErrorMapper.outcome(for: error) == .cancelled ? .cancelled : .failed
            }
        }
    }

    func cancel() {
        if let controller, #available(iOS 16.0, macOS 13.0, *) { controller.cancel() }
        controller = nil
        finish(.error(ASAuthorizationError(.canceled)))
    }

    /// What a controller answered, from the delegate. Only the current controller's first answer counts: a sheet
    /// closed by a newer request, or a second callback, answers nobody.
    func receive(_ answer: SystemPasskeyAnswer, from controller: ASAuthorizationController) {
        guard controller === self.controller else { return }
        finish(answer)
    }

    /// Shows the sheet for `request`, one at a time (a new request closes the last), and returns its answer as `read`
    /// turns it into an outcome; `fallback` if the request is dropped without one. With `closesWhenCancelled`, a
    /// request whose task is cancelled while the sheet is up closes it, so the wait ends as a cancel; without it, only
    /// `cancel()` does.
    private func perform<Outcome>(_ request: ASAuthorizationRequest, fallback: Outcome, closesWhenCancelled: Bool,
                                  read: @escaping (SystemPasskeyAnswer) -> Outcome) async -> Outcome {
        cancel()
        let controller = makeController([request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        let outcome = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let once = OneShotContinuation(continuation, fallback: fallback)
                answer = { once.resume(returning: read($0)) }
                controller.performRequests()
            }
        } onCancel: {
            guard closesWhenCancelled else { return }
            Task { @MainActor [weak self] in
                if self?.controller === controller { self?.cancel() }
            }
        }
        if self.controller === controller { self.controller = nil }
        return outcome
    }

    private func finish(_ result: SystemPasskeyAnswer) {
        let pending = answer
        answer = nil
        pending?(result)
    }

    /// The window for the sheet: the key window of a scene in the foreground (an iPad or visionOS app can have several
    /// scenes, each with its own key window), else a visible one.
    static func keyWindow() -> ASPresentationAnchor? {
        #if os(macOS)
        return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first(where: \.isVisible)
        #else
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let live = scenes.filter { $0.activationState == .foregroundActive }
        let windows = (live.isEmpty ? scenes : live).flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first(where: { !$0.isHidden }) ?? windows.first
        #endif
    }
}

/// What the system sheet answered, before the request that showed it reads it.
enum SystemPasskeyAnswer {
    /// The credential the sheet returned: a passkey signed in with, or one created.
    case credential(Any)
    case error(Error)
}

extension SystemPasskeyAuthorizer: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        receive(.credential(authorization.credential), from: controller)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        #if DEBUG
        if controller === self.controller, let hint = PasskeyAuthorizationErrorMapper.debugHint(for: error) {
            print("[Auth0UniversalComponents] \(hint)")
        }
        #endif
        receive(.error(error), from: controller)
    }
}

extension SystemPasskeyAuthorizer: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let window = anchor() { return window }
        #if DEBUG
        // Said here, so a sheet that then fails isn't put down to the Associated Domains setup.
        print("[Auth0UniversalComponents] The passkey sheet found no window to show on.")
        #endif
        return ASPresentationAnchor()
    }
}
