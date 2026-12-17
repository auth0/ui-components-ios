import Auth0
import Foundation

/// Sign-up over Auth0's Embedded Authorize loop: authorize → signup → identify → challenge → verify → confirm. Every
/// step but the last answers with `insufficient_authorization` and the `nextActions` to take, which is read as the
/// next menu.
final class Auth0SignupInteractor: SignupInteracting {

    private let client: EmbeddedAuthClient
    private let credentialsDelivery: CredentialsDelivering
    private let connection: String?
    /// The app set up passkeys, so the sign-up can create one. Otherwise an offer is dropped as soon as it's read.
    private let createsPasskeys: Bool
    /// Something runs what the tenant asks for after the account is created, so a confirmation answered with more to
    /// do is handed over (`SignupAdditionalStepRequired`) instead of ending the sign-up.
    private let handsOver: Bool
    /// What this sign-up asks for. A menu that asks for more than one kind starts on a required one.
    private(set) var roles = SignupRoles(required: [])

    init(client: EmbeddedAuthClient, credentialsDelivery: CredentialsDelivering, connection: String? = nil,
         createsPasskeys: Bool = false, handsOver: Bool = false) {
        self.client = client
        self.credentialsDelivery = credentialsDelivery
        self.connection = connection
        self.createsPasskeys = createsPasskeys
        self.handsOver = handsOver
    }

    /// Reads `clientId`/`domain` from `Auth0.plist`. `additionalStepCapabilities` are the extra steps whatever runs the
    /// additional step can render; with any, a confirmation the tenant answers with more to do is handed over, and
    /// without any it ends the sign-up.
    convenience init(credentialsDelivery: CredentialsDelivering, session: URLSession = .shared, bundle: Bundle = .main,
                     connection: String? = nil, createsPasskeys: Bool = false,
                     additionalStepCapabilities: [EmbeddedCapability] = []) {
        let auth = EmbeddedAuthFactory.create(session: session, bundle: bundle)
        self.init(client: LiveEmbeddedAuthClient(auth: auth,
                                                 capabilities: Self.capabilities(adding: additionalStepCapabilities)),
                  credentialsDelivery: credentialsDelivery, connection: connection, createsPasskeys: createsPasskeys,
                  handsOver: !additionalStepCapabilities.isEmpty)
    }

    /// `capabilities`, then the additional step's, each once.
    static func capabilities(adding additional: [EmbeddedCapability]) -> [EmbeddedCapability] {
        var all = capabilities
        for capability in additional where !all.contains(capability) { all.append(capability) }
        return all
    }

    /// Sign-up's own steps, then each kind's, once each. Nothing is advertised that has no screen. There is no
    /// capability for a passkey at sign-up (`confirmSignup` covers it): the server offers one whatever is sent here,
    /// so a sign-up that doesn't create passkeys drops the offer itself.
    static var capabilities: [EmbeddedCapability] {
        var all: [EmbeddedCapability] = [.signup, .confirmSignup]
        for capability in SignupIdentifierKind.allCases.flatMap(\.capabilities) where !all.contains(capability) {
            all.append(capability)
        }
        return all
    }

    // MARK: SignupInteracting

    func open() async throws -> SignupMenu {
        // What an earlier open read doesn't carry over: a sign-up that fails to open has no roles.
        roles = SignupRoles(required: [])
        guard let connection else { throw Auth0EmbeddedAuthError.discoveryConnectionMissing }
        let initial = try await nextActions { try await client.authorize(connection: connection) }
        guard let offer = SignupOffer(in: initial), offer.isSupported(creatingPasskeys: createsPasskeys) else {
            throw SignupUnavailable()
        }
        roles = offer.roles
        return menu(try await nextActions { try await client.signup() })
    }

    func identify(_ identifier: SignupIdentifierValue) async throws -> SignupMenu {
        let type = identifier.kind.identifierType
        return menu(try await nextActions { try await client.identify(identifier.value, type: type) })
    }

    func sendCode(_ challenge: SignupChallenge, via delivery: CodeDelivery) async throws {
        _ = try await nextActions {
            switch delivery {
            case .email: try await client.challengeEmail(index: challenge.index)
            case .text: try await client.challengePhone(index: challenge.index, deliveryMethod: .text)
            case .voice: try await client.challengePhone(index: challenge.index, deliveryMethod: .voice)
            }
        }
    }

    func verify(code: String) async throws -> SignupProgress {
        do {
            // Credentials here mean the email already had an account: the server signed that user in.
            try deliver(try await client.verifyOtp(code, type: .oob))
            return .authenticated
        } catch let error as EmbeddedAuthError {
            return .next(menu(try Self.continuation(of: error)))
        }
    }

    func confirm(password: String?) async throws {
        do {
            try deliver(try await client.confirmSignup(password: password))
            // Only here: credentials from a verified code mean the server signed an existing user in.
            credentialsDelivery.accountCreated()
        } catch let error as EmbeddedAuthError {
            // The password's rejections are continuations too, and come out as their failure with the answer's menu.
            // Any other continuation means the tenant wants more than sign-up gave (a second factor, say): handed over
            // when something runs it, and otherwise the end, since sending the confirmation again gets the same answer.
            if let refusal = refusal(in: error) { throw refusal }
            try handOverOrEnd(Self.continuation(of: error))
        }
    }

    func confirm(passkey: PasskeyRegistration) async throws -> SignupMenu? {
        do {
            try deliver(try await client.confirmSignup(passkey: passkey))
            credentialsDelivery.accountCreated()
            return nil
        } catch let error as EmbeddedAuthError {
            switch error.reason {
            // The server's answer carries a new offer, or none: the next passkey answers that one.
            case let .insufficientAuthorization(.passkeyRegistrationFailed, nextActions):
                return menu(nextActions)
            // Nothing was sent, and the offer still holds.
            case .invalidInput: throw SignupFailure.passkeyNotCreated
            // Whether the account exists is unknown, and the challenge may be spent: the offer is over.
            case .network: throw SignupFailure.passkeyUnavailable
            default:
                // As for a password: a refusal (an Action's, say) comes with the answer's menu, and its new offer; any
                // other continuation means the tenant wants more than sign-up gives.
                if let refusal = refusal(in: error) { throw refusal }
                try handOverOrEnd(Self.continuation(of: error))
            }
        }
    }

    // MARK: Helpers

    /// What the tenant asks for after the account is created: the hand-over when something runs it, else the end.
    private func handOverOrEnd(_ nextActions: [NextAction]) throws -> Never {
        guard handsOver, !nextActions.isEmpty else { throw SignupFailure.ended }
        let delivery = AccountCreatingDelivery(delivery: credentialsDelivery)
        throw SignupAdditionalStepRequired(context: AdditionalStepContext(nextActions: nextActions, client: client,
                                                                          credentialsDelivery: delivery))
    }

    private func menu(_ actions: [NextAction]) -> SignupMenu {
        let menu = SignupMenu(actions, preferring: roles.required)
        return createsPasskeys ? menu : menu.withoutPasskey()
    }

    /// A confirmation the server refused on the session it keeps: the failure, with the menu its answer holds. `nil`
    /// for anything else, which `continuation(of:)` reads.
    private func refusal(in error: EmbeddedAuthError) -> SignupRefusal? {
        guard case let .insufficientAuthorization(_, nextActions) = error.reason,
              let failure = SignupFailure(error) else { return nil }
        return SignupRefusal(failure: failure, menu: menu(nextActions))
    }

    /// Runs one step that always answers with the next menu, and returns it.
    private func nextActions(after step: () async throws -> Void) async throws -> [NextAction] {
        do {
            try await step()
            throw Auth0EmbeddedAuthError.requestFailed(message: nil)    // ended without asking for anything
        } catch let error as EmbeddedAuthError {
            return try Self.continuation(of: error)
        }
    }

    /// A continuation's menu, or the failure it stands for. Only a request that never arrived is left: the session is
    /// still there, so it goes full screen with "Try again". The server's own words are shown only for a transport
    /// error, never for anything it said.
    private static func continuation(of error: EmbeddedAuthError) throws -> [NextAction] {
        if let failure = SignupFailure(error) { throw failure }
        guard case let .insufficientAuthorization(_, nextActions) = error.reason else {
            throw Auth0EmbeddedAuthError.requestFailed(message: error.cause is URLError ? error.displayMessage : nil)
        }
        return nextActions
    }

    private func deliver(_ credentials: Credentials) throws {
        // A screen that was dismissed while the request ran doesn't hand the app credentials it can't expect.
        try Task.checkCancellation()
        do {
            try credentialsDelivery.deliver(credentials: credentials)
        } catch {
            throw CredentialsNotSavedError()
        }
    }
}
