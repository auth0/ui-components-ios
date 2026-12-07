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

    /// The app's key window, for the sheet to sit over.
    static func keyWindow() -> ASPresentationAnchor? {
        #if os(macOS)
        return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first
        #else
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
        #endif
    }
}

extension SystemPasskeyAuthorizer: ASAuthorizationControllerDelegate {
    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        // A sheet closed by a newer request answers nobody.
        guard controller === self.controller else { return }
        guard let credential = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion else {
            finish(.failed)
            return
        }
        finish(.assertion(PasskeyAssertion(credential)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        guard controller === self.controller else { return }
        #if DEBUG
        if let hint = PasskeyAuthorizationErrorMapper.debugHint(for: error) {
            print("[Auth0UniversalComponents] \(hint)")
        }
        #endif
        finish(PasskeyAuthorizationErrorMapper.outcome(for: error))
    }
}

extension SystemPasskeyAuthorizer: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        anchor() ?? ASPresentationAnchor()
    }
}
