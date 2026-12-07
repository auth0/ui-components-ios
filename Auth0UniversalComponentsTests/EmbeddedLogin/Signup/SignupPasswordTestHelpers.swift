import Auth0
@testable import Auth0UniversalComponents

// Sign-ups whose connection collects a password, scripted with the server's answers in Auth0.swift 4.0.0-beta.4's
// wire format: `authentication_methods.password.required` on the offer, `password_complexity_options` on the
// confirmation.

extension SignupHarness {
    /// The rules the scripts send: at least 8 characters, a lowercase letter and a number.
    static let passwordRules = Fixtures.confirmSignup(minLength: 8)
    /// A password that meets them, and one that doesn't.
    static let goodPassword = "sunrise42"
    static let weakPassword = "sunrise"

    /// A one-identifier sign-up (`kind`) that collects a password, `required` or optional. Nothing is opened yet.
    static func withPassword(required: Bool = true, kind: SignupIdentifierKind = .email) -> SignupHarness {
        let harness = SignupHarness(kind: kind)
        let script = harness.client.scripted
        script.authorizeResults = [Fixtures.needs([kind == .email
            ? Fixtures.signup(password: required)
            : Fixtures.signup(email: nil, phone: true, password: required)])]
        script.verifyOtpResults = [.failure(Fixtures.needs([passwordRules]))]
        return harness
    }

    /// As `withPassword`, up to the password screen.
    static func onThePasswordScreen(required: Bool = true, kind: SignupIdentifierKind = .email) async -> SignupHarness {
        let harness = withPassword(required: required, kind: kind)
        await harness.onTheCodeScreen(kind == .email ? email : phone)
        if kind == .phone, case .chooseDelivery = harness.sut.step { await harness.sut.send(.chooseDelivery(.text)) }
        await harness.sut.send(.submitCode("123456"))
        return harness
    }

    /// A sign-up with an email and a phone number (`pair`) that also collects a password. Nothing is opened yet.
    static func withPassword(_ pair: Pair, required: Bool = true) -> SignupHarness {
        let harness = SignupHarness(pair: pair)
        let script = harness.client.scripted
        let emailRequired = pair != .emailOptionalPhoneRequired
        let phoneRequired = pair != .emailRequiredPhoneOptional
        let identifySecond = pair == .emailOptionalPhoneRequired ? Fixtures.identifyEmail : Fixtures.identifyPhone
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(email: emailRequired, phone: phoneRequired,
                                                                   password: required)])]
        // The first code: the other identifier is left (and, when it is optional, the account can be created). The
        // second: only the account.
        let afterFirst = pair == .bothRequired ? [identifySecond] : [identifySecond, passwordRules]
        script.verifyOtpResults = [.failure(Fixtures.needs(afterFirst)), .failure(Fixtures.needs([passwordRules]))]
        return harness
    }

    /// The password step on screen; `nil` (and the test fails) when something else is.
    var passwordStep: SignupPasswordStep? {
        guard case let .collectPassword(step) = sut.step else { return nil }
        return step
    }

    /// The passwords sent with each account request, in order; `nil` for none.
    var confirmedPasswords: [String?] { client.scripted.confirmedPasswords }
}
