import AuthenticationServices
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Shows the system passkey sheet with `ASAuthorizationController`: one at a time, answered once, and closed when the
/// login goes away.
@MainActor
final class SystemPasskeyAuthorizer: NSObject, PasskeyAuthorizing {

    typealias ControllerFactory = @MainActor ([ASAuthorizationRequest]) -> ASAuthorizationController

    private let makeController: ControllerFactory
    private let anchor: @MainActor () -> ASPresentationAnchor?
    private var controller: ASAuthorizationController?
    private var pending: OneShotContinuation<PasskeyOutcome>?

    /// `makeController` and `anchor` are replaced in tests.
    init(makeController: @escaping ControllerFactory = { ASAuthorizationController(authorizationRequests: $0) },
         anchor: @escaping @MainActor () -> ASPresentationAnchor? = SystemPasskeyAuthorizer.keyWindow) {
        self.makeController = makeController
        self.anchor = anchor
    }

    func assertion(for challenge: PasskeyChallenge) async -> PasskeyOutcome {
        // One sheet at a time: a new request closes the last.
        cancel()
        let controller = makeController([PasskeyAssertionRequestBuilder.request(for: challenge)])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        let outcome = await withCheckedContinuation { continuation in
            pending = OneShotContinuation(continuation, fallback: .cancelled)
            controller.performRequests()
        }
        if self.controller === controller { self.controller = nil }
        return outcome
    }

    func cancel() {
        if let controller, #available(iOS 16.0, macOS 13.0, *) { controller.cancel() }
        controller = nil
        finish(.cancelled)
    }

    private func finish(_ outcome: PasskeyOutcome) {
        pending?.resume(returning: outcome)
        pending = nil
    }

    /// What a controller answered, from the delegate. Only the current controller's first answer counts: a sheet
    /// closed by a newer request, or a second callback, answers nobody.
    func receive(_ outcome: PasskeyOutcome, from controller: ASAuthorizationController) {
        guard controller === self.controller else { return }
        finish(outcome)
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

extension SystemPasskeyAuthorizer: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        receive(.reading(authorization.credential), from: controller)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        #if DEBUG
        if controller === self.controller, let hint = PasskeyAuthorizationErrorMapper.debugHint(for: error) {
            print("[Auth0UniversalComponents] \(hint)")
        }
        #endif
        receive(PasskeyAuthorizationErrorMapper.outcome(for: error), from: controller)
    }
}

extension SystemPasskeyAuthorizer: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let window = anchor() { return window }
        #if DEBUG
        // Said here, so a sheet that then fails isn't put down to the Associated Domains setup.
        print("[Auth0UniversalComponents] Passkey sign-in found no window to show the sheet on.")
        #endif
        return ASPresentationAnchor()
    }
}
