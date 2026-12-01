import Auth0
@testable import Auth0UniversalComponents

// Helpers that more than one sign-up test file uses.

extension SignupHarness {
    /// The identify calls for `email` and `phone`, as the client records them.
    static let emailIdentify = StubEmbeddedAuthClient.Call.identify("sarah.doe@example.com", type: .email)
    static let phoneIdentify = StubEmbeddedAuthClient.Call.identify("+15551234567", type: .phone)

    /// A sign-up for `pair`, opened: the form is on screen.
    static func opened(_ pair: Pair) async -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        await harness.sut.send(.start)
        return harness
    }

    /// How many times the client was sent `call`.
    func count(of call: StubEmbeddedAuthClient.Call) -> Int {
        client.calls.filter { $0 == call }.count
    }

    /// How many of the client's calls `matches`.
    func count(where matches: (StubEmbeddedAuthClient.Call) -> Bool) -> Int {
        client.calls.filter(matches).count
    }
}

extension StubEmbeddedAuthClient.Call {
    var isChallengePhone: Bool {
        if case .challengePhone = self { return true } else { return false }
    }

    var isVerify: Bool {
        if case .verifyOtp = self { return true } else { return false }
    }
}

extension SignupOffer {
    /// The offer of a sign-up that asks for `identifiers`, each a type and whether it is required.
    static func of(_ identifiers: (IdentifierType, Bool)...) -> SignupOffer {
        SignupOffer(identifiers.map { SignupIdentifier(type: $0.0, isRequired: $0.1) })
    }
}
