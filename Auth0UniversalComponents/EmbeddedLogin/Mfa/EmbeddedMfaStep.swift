import Auth0
import Combine
import SwiftUI

/// Plugs the MFA Core into Embedded Login's additional step. This is the only place that knows both sides: it reads the
/// server's menu with each factor's binding, builds the factors over this sign-in, runs the Core, and reports back to
/// the login in the login's own words.
///
/// To support another factor, add its binding to `bindings`. Neither the login nor the Core changes.
@MainActor
final class EmbeddedMfaStep: ObservableObject, AdditionalStepProviding {
    /// The app's current settings. Read when a flow starts, so a later change reaches the next sign-in.
    var configuration: MfaConfiguration
    private let clock: MfaClock
    private let bindings: [EmbeddedFactorBinding]
    /// The app's `onMfaError`, if it set one. Told how a flow ended without signing in (a cancel isn't one: the user is
    /// still in the login).
    var errorHandler: ((MfaError) -> MfaErrorHandling)?

    /// - Parameter bindings: The factors this login can run. Defaults to the ones that ship.
    init(configuration: MfaConfiguration = MfaConfiguration(), clock: MfaClock = SystemMfaClock(),
         bindings: [EmbeddedFactorBinding]? = nil) {
        self.configuration = configuration
        self.clock = clock
        self.bindings = bindings ?? [EmbeddedPushBinding(), EmbeddedPhoneCodeBinding(delivery: .text),
                                     EmbeddedPhoneCodeBinding(delivery: .voice),
                                     EmbeddedEmailCodeBinding(),
                                     EmbeddedTotpBinding(),
                                     EmbeddedRecoveryCodeBinding()]
    }

    /// The factors a sign-up can set up for a new user. The server decides whether and which: it offers them only
    /// when the tenant's policy asks for a second step, and the sign-up shows none the server does not offer. The
    /// recovery code comes with them, since a tenant that asks for a second factor can ask for one to save after it.
    static var enrollmentBindings: [EmbeddedFactorBinding] {
        [EmbeddedPhoneEnrollmentBinding(), EmbeddedTotpEnrollmentBinding(), EmbeddedRecoveryCodeEnrollmentBinding()]
    }

    /// What to advertise to `authorize` so the server only routes to factors that are plugged in.
    var capabilities: [EmbeddedCapability] {
        var seen: [EmbeddedCapability] = []
        for capability in bindings.flatMap(\.capabilities) where !seen.contains(capability) { seen.append(capability) }
        return seen
    }

    func makeSession(context: AdditionalStepContext, delegate: AdditionalStepDelegate) -> AdditionalStepSession {
        let stager = EmbeddedMfaStager(delivery: context.credentialsDelivery)
        let menu: ([NextAction]) -> [MfaFactorOffer] = { [bindings] next in bindings.flatMap { $0.offers(in: next) } }
        // One gate per sign-in, shared by every factor in it.
        let services = EmbeddedFactorServices(client: context.client, stager: stager, gate: EmbeddedRequestGate(),
                                              menu: menu)
        let session = EmbeddedMfaSession(
            offers: menu(context.nextActions), registry: MfaFactorRegistry(bindings.map { $0.makeFactor(services) }),
            stager: stager, configuration: configuration, clock: clock, delegate: delegate,
            errorHandler: { [weak self] in self?.errorHandler })
        return session
    }
}

/// One running MFA flow, seen from the login.
@MainActor
final class EmbeddedMfaSession: AdditionalStepSession {
    let controller: MfaController
    private let configuration: MfaConfiguration
    private weak var delegate: AdditionalStepDelegate?

    init(offers: [MfaFactorOffer], registry: MfaFactorRegistry, stager: EmbeddedMfaStager,
         configuration: MfaConfiguration, clock: MfaClock, delegate: AdditionalStepDelegate,
         errorHandler: @escaping () -> ((MfaError) -> MfaErrorHandling)?) {
        self.configuration = configuration
        self.delegate = delegate
        var finish: ((MfaError?) -> Void)?
        controller = MfaController(
            initialOffers: offers, registry: registry, committer: stager, messages: configuration.messages,
            clock: clock,
            exit: .startOver, onFinish: { finish?($0) },
            onLeave: { [weak delegate] in delegate?.additionalStepRequestedRestart() })
        if case let .headless(stream) = configuration.presentation { controller.publish(to: stream) }
        finish = { [weak delegate] error in
            guard let error else { delegate?.additionalStepDidFinish(.completed); return }
            switch error {
            case .cancelled:
                delegate?.additionalStepDidFinish(.cancelled)
            case .noEligibleFactors:
                // Nothing else is on screen for this error, so the app says whether it took over. A handler that only
                // observes (logging) must not remove the SDK's own screen and leave the user on a spinner.
                let handling = errorHandler()?(error) ?? .notHandled
                delegate?.additionalStepDidFinish(.unavailable(reported: handling == .handled))
            default:
                // The engine's error screen is already showing, with a way out: the answer changes nothing.
                _ = errorHandler()?(error)
                delegate?.additionalStepDidFinish(.failed)
            }
        }
    }

    var view: AnyView { AnyView(MfaHostView(controller: controller, configuration: configuration)) }
    var isFinished: Bool { controller.isFinished }
    func start() { controller.start() }
    func cancel() {
        controller.send(.cancel)
        controller.detach()
    }

    func cancelAndWait() async {
        controller.detach()
        await controller.cancelAndWait()
    }
}
