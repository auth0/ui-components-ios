import Auth0
import Foundation
@testable import Auth0UniversalComponents

/// A sign-up over `SessionAwareEmbeddedAuthClient`, scripted with the menus of a sign-up that goes straight through.
/// Tests override what they need on `client.scripted`.
@MainActor
struct SignupHarness {
    typealias Fixtures = EmbeddedAuthFixtures

    final class Delivered {
        var credentials: [Credentials] = []
        var failsToSave = false
        /// For each time the app was told an account was created, how many credentials it had by then.
        var credentialsAtAccountCreated: [Int] = []
    }

    static let email = SignupIdentifierValue(kind: .email, value: "sarah.doe@example.com")
    static let phone = SignupIdentifierValue(kind: .phone, value: "+15551234567")
    /// The number as the server masks it in a challenge.
    static let maskedPhone = "+1XXXXXX4567"

    let client = SessionAwareEmbeddedAuthClient()
    let delivered = Delivered()
    /// Between the coordinator and the interactor: holds a call until a test lets it go, to look at the screen while
    /// a request is in flight. Passes everything through otherwise.
    let gate: SuspendableSignupInteractor
    let sut: SignupFlowCoordinator

    /// A connection that signs up with an email and a phone number: who is required, and so who goes first.
    enum Pair {
        case bothRequired
        case emailRequiredPhoneOptional
        case emailOptionalPhoneRequired
    }

    /// `kind` is what the connection signs up with: the script answers with that kind's menus. `pair` is a connection
    /// with two identifiers instead: the script answers with the lists of that sign-up, up to the account.
    /// `passkeys` is the system sheet of an app that set up passkeys; `nil` is one that hasn't.
    init(connection: String? = "db", kind: SignupIdentifierKind = .email, pair: Pair? = nil,
         passkeys: ScriptedPasskeyAuthorizer? = nil, additionalStep: AdditionalStepProviding? = nil) {
        let delivered = delivered
        let handOver = CredentialsHandOver { credentials in
            if delivered.failsToSave { throw CredentialsNotSavedError() }
            delivered.credentials.append(credentials)
        }
        handOver.onAccountCreated = { delivered.credentialsAtAccountCreated.append(delivered.credentials.count) }
        let interactor = Auth0SignupInteractor(client: client, credentialsDelivery: handOver, connection: connection,
                                               createsPasskeys: passkeys != nil, handsOver: additionalStep != nil)
        gate = SuspendableSignupInteractor(interactor)
        sut = SignupFlowCoordinator(interactor: gate, passkeyAuthorizer: passkeys, additionalStep: additionalStep)
        // Signup, then identify, challenge, verify, confirm.
        let script = client.scripted
        if let pair {
            Self.script(pair, on: script)
            return
        }
        switch kind {
        case .email:
            script.authorizeResults = [Fixtures.needs([Fixtures.signup()])]
            script.signupResults = [Fixtures.needs([Fixtures.identifyEmail])]
            script.identifyResults = [Fixtures.needs([Fixtures.challengeEmail, Fixtures.identifyEmail])]
            script.challengeEmailResults = [Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail,
                                                            Fixtures.identifyEmail])]
        case .phone:
            let challenge = Fixtures.challengePhone(masked: Self.maskedPhone)
            script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: nil, phone: true)])]
            script.signupResults = [Fixtures.needs([Fixtures.identifyPhone])]
            script.identifyResults = [Fixtures.needs([challenge, Fixtures.identifyPhone])]
            script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, challenge, Fixtures.identifyPhone])]
        }
        script.verifyOtpResults = [.failure(Fixtures.needs([Fixtures.confirmSignup]))]
    }

    /// A connection with the email first, whose phone only takes texts: no choice is asked, and its code goes at once.
    static func withTextOnlyPhone(_ pair: Pair) -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        let script = harness.client.scripted
        let challenge = Fixtures.challengePhone(index: 1, masked: maskedPhone, methods: ["text"])
        let confirm = pair == .bothRequired ? [] : [Fixtures.confirmSignup]
        script.identifyResults = [script.identifyResults[0],
                                  Fixtures.needs([challenge, Fixtures.identifyPhone] + confirm)]
        script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, challenge, Fixtures.identifyPhone]
                                                       + confirm)]
        return harness
    }

    /// Opens the sign-up, enters the identifier and lands on the code screen.
    func onTheCodeScreen(_ identifier: SignupIdentifierValue = SignupHarness.email) async {
        await sut.send(.start)
        await sut.send(.submitIdentifier(identifier))
    }

    /// The server's lists for the two identifiers, in the order they are sent: the first one's code, then the second
    /// one's, then the account. While a code is on its way, the menu still offers the other identifier.
    private static func script(_ pair: Pair, on script: StubEmbeddedAuthClient) {
        let emailRequired = pair != .emailOptionalPhoneRequired
        let phoneRequired = pair != .emailRequiredPhoneOptional
        let firstIsEmail = pair != .emailOptionalPhoneRequired
        let phoneChallenge = Fixtures.challengePhone(index: 1, masked: maskedPhone)
        // What the menu keeps offering once every required identifier is verified.
        let confirm = pair == .bothRequired ? [] : [Fixtures.confirmSignup]
        let identifyFirst = firstIsEmail ? Fixtures.identifyEmail : Fixtures.identifyPhone
        let identifySecond = firstIsEmail ? Fixtures.identifyPhone : Fixtures.identifyEmail
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: emailRequired, phone: phoneRequired)])]
        script.signupResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone])]
        if firstIsEmail {
            script.identifyResults = [Fixtures.needs([Fixtures.challengeEmail, identifyFirst, identifySecond])]
            script.challengeEmailResults = [Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail,
                                                            identifyFirst, identifySecond])]
        } else {
            script.identifyResults = [Fixtures.needs([phoneChallenge, identifyFirst, identifySecond])]
            script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, phoneChallenge, identifyFirst,
                                                            identifySecond])]
        }
        // The first code is accepted: the second identifier is what is left to enter, and the account when optional.
        script.verifyOtpResults = [.failure(Fixtures.needs([identifySecond] + confirm)),
                                   .failure(Fixtures.needs([Fixtures.confirmSignup]))]
        // The second identifier, once it is sent.
        script.identifyResults.append(Fixtures.needs(firstIsEmail
            ? [phoneChallenge, identifySecond] + confirm
            : [Fixtures.challengeEmail, identifySecond] + confirm))
        if firstIsEmail {
            script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, phoneChallenge, identifySecond]
                                                           + confirm)]
        } else {
            script.challengeEmailResults = [Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail,
                                                            identifySecond] + confirm)]
        }
    }
}

/// A `SignupInteracting` that can hold one kind of call until `release()`, so a test sees the sign-up while its request
/// is on its way. It holds nothing by default.
@MainActor
final class SuspendableSignupInteractor: SignupInteracting {

    enum Call { case verify, confirm }

    private let base: SignupInteracting
    /// The calls held when they come.
    var holds: Set<Call> = []
    /// A call is held right now.
    private(set) var isHolding = false
    private var waiting: CheckedContinuation<Void, Never>?

    init(_ base: SignupInteracting) { self.base = base }

    var roles: SignupRoles { base.roles }

    /// Lets the held call go on, and holds nothing from then on.
    func release() {
        holds = []
        isHolding = false
        waiting?.resume()
        waiting = nil
    }

    /// Returns once a call is held.
    func untilHolding() async {
        while !isHolding { await Task.yield() }
    }

    private func hold(_ call: Call) async {
        guard holds.contains(call) else { return }
        isHolding = true
        await withCheckedContinuation { waiting = $0 }
    }

    func open() async throws -> SignupMenu { try await base.open() }
    func identify(_ identifier: SignupIdentifierValue) async throws -> SignupMenu {
        try await base.identify(identifier)
    }
    func sendCode(_ challenge: SignupChallenge, via delivery: CodeDelivery) async throws {
        try await base.sendCode(challenge, via: delivery)
    }
    func verify(code: String) async throws -> SignupProgress {
        await hold(.verify)
        return try await base.verify(code: code)
    }
    func confirm(password: String?) async throws {
        await hold(.confirm)
        try await base.confirm(password: password)
    }

    func confirm(passkey: PasskeyRegistration) async throws -> SignupMenu? {
        await hold(.confirm)
        return try await base.confirm(passkey: passkey)
    }
}
