import Auth0
import Testing
@testable import Auth0UniversalComponents

/// Back and Edit from the password screen: the verified identifiers stay, and Continue with nothing changed comes back
/// to the password screen without a request.
@MainActor
@Suite struct SignupPasswordNavigationTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let password = SignupHarness.goodPassword

    // MARK: One identifier

    @Test func back_thenTheSameEmail_returnsToThePassword_withNothingSent() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        let passwordScreen = harness.sut.step
        let callsBefore = harness.client.calls

        #expect(harness.sut.goBack() == .movedBack)
        #expect(harness.sut.step == .collectIdentifier(.email))
        #expect(harness.sut.entered == email, "the entry is filled in")

        await harness.sut.send(.submitIdentifier(email))

        #expect(harness.sut.step == passwordScreen)
        #expect(harness.client.calls == callsBefore)
        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
    }

    @Test func back_thenAnotherEmail_startsANewSignup() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        let script = harness.client.scripted
        script.authorizeResults = [Fixtures.needs([Fixtures.signup(password: true)])]
        script.signupResults = [Fixtures.needs([Fixtures.identifyEmail])]
        script.identifyResults = [Fixtures.needs([Fixtures.challengeEmail, Fixtures.identifyEmail])]
        script.challengeEmailResults = [Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail,
                                                        Fixtures.identifyEmail])]
        let other = SignupIdentifierValue(kind: .email, value: "sam.lee@example.com")

        harness.sut.goBack()
        await harness.sut.send(.submitIdentifier(other))

        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(code.identifier == other)
        #expect(harness.count { if case .authorize = $0 { return true } else { return false } } == 2,
                "the old sign-up's code is spent: a new one opens")
        #expect(harness.sut.passwordStep == nil)
    }

    @Test func back_isIgnored_whileTheAccountIsCreated() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.gate.holds = [.confirm]
        let request = Task { await harness.sut.send(.submitPassword(password)) }
        await harness.gate.untilHolding()

        #expect(harness.sut.goBack() == .ignored)

        harness.gate.release()
        await request.value
        #expect(harness.sut.step == .authenticated)
    }

    @Test func back_forgetsWhatWasSentForThePassword() async {
        let harness = await SignupHarness.onThePasswordScreen()
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.needs([SignupHarness.passwordRules],
                                                                                subReason: "invalid_password"))]
        await harness.sut.send(.submitPassword("password1"))

        harness.sut.goBack()

        #expect(harness.sut.pendingPassword == nil)
        #expect(harness.sut.inputError == nil)
    }

    // MARK: Two identifiers

    @Test func back_showsTheFormWithTheVerifiedOnesLocked_andContinueReturns() async throws {
        let harness = SignupHarness.withPassword(.bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))
        let passwordScreen = harness.sut.step
        let callsBefore = harness.client.calls

        #expect(harness.sut.goBack() == .movedBack)
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(form.fields.map(\.isLocked) == [true, true])

        await harness.sut.send(.submitForm([email, phone]))

        #expect(harness.sut.step == passwordScreen)
        #expect(harness.client.calls == callsBefore, "nothing is sent")
    }

    @Test func back_thenContinue_withNoRulesToShow_sendsNothing() async throws {
        // The confirmation lists no rules, and the server answers that the account needs a password.
        let harness = SignupHarness.withPassword(.bothRequired)
        let script = harness.client.scripted
        script.verifyOtpResults[1] = .failure(Fixtures.needs([Fixtures.confirmSignup]))
        script.confirmSignupResults = [.failure(Fixtures.needs([Fixtures.confirmSignup],
                                                               subReason: "password_required"))]
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))
        let passwordScreen = harness.sut.step
        #expect(harness.passwordStep?.isRequired == true)
        let callsBefore = harness.client.calls

        harness.sut.goBack()
        await harness.sut.send(.submitForm([email, phone]))

        #expect(harness.sut.step == passwordScreen)
        #expect(harness.client.calls == callsBefore, "the answer is known: nothing is sent again")
        #expect(!harness.sut.accountPending)
    }

    @Test func back_thenTheOptionalPhoneAdded_verifiesItBeforeThePasswordAgain() async throws {
        let harness = SignupHarness.withPassword(.emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.passwordStep != nil)

        harness.sut.goBack()
        await harness.sut.send(.submitForm([email, phone]))
        #expect(harness.count(of: SignupHarness.phoneIdentify) == 1)
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))

        #expect(harness.passwordStep != nil)
        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
    }
}
