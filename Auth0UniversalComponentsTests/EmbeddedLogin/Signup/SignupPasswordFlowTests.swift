import Auth0
import Testing
@testable import Auth0UniversalComponents

/// Sign-ups whose connection collects a password: the password screen comes after the last verified identifier, and
/// the password goes with the request that creates the account.
@MainActor
@Suite struct SignupPasswordFlowTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let password = SignupHarness.goodPassword

    // MARK: One identifier

    @Test func aRequiredPassword_isAskedFor_afterTheCode_andSentWithTheAccount() async throws {
        let harness = await SignupHarness.onThePasswordScreen()
        let step = try #require(harness.passwordStep)
        #expect(step.rules == SignupPasswordRules(minLength: 8, characterTypes: [.lowercase, .number],
                                                  isRequired: true))
        #expect(step.account == email)
        #expect(!harness.client.calls.contains(.confirmSignup), "nothing is created before the password")

        await harness.sut.send(.submitPassword(password))

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password])
        #expect(harness.delivered.credentials.count == 1)
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func theFirstAnswer_saysTheConfirmationsPasswordIsRequired() async throws {
        // On the wire the confirmation never says it; the SDK and this flow read it from the offer.
        let harness = await SignupHarness.onThePasswordScreen(required: true)
        #expect(try #require(harness.passwordStep).isRequired)
    }

    @Test func anOptionalPassword_canBeLeftOut() async throws {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        #expect(try !#require(harness.passwordStep).isRequired)

        await harness.sut.send(.continueWithoutPassword)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [nil])
        #expect(harness.delivered.credentialsAtAccountCreated == [1])
    }

    @Test func anOptionalPassword_canBeSet() async {
        let harness = await SignupHarness.onThePasswordScreen(required: false)
        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password])
    }

    @Test func aRequiredPassword_isNeverLeftOut() async throws {
        let harness = await SignupHarness.onThePasswordScreen(required: true)
        let screen = harness.sut.step

        await harness.sut.send(.continueWithoutPassword)

        #expect(harness.sut.step == screen)
        #expect(!harness.client.calls.contains(.confirmSignup))
    }

    @Test func aConnectionWithoutAPassword_createsTheAccountAfterTheCode_asBefore() async {
        let harness = SignupHarness()
        await harness.onTheCodeScreen()
        await harness.sut.send(.submitCode("123456"))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [nil])
    }

    @Test func aPhoneSignup_asksForThePassword_afterThePhonesCode() async throws {
        let harness = await SignupHarness.onThePasswordScreen(kind: .phone)
        #expect(try #require(harness.passwordStep).account == phone)
        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
    }

    @Test func thePasswordAndSubmitWhileNotOnItsScreen_doNothing() async {
        let harness = SignupHarness.withPassword()
        await harness.onTheCodeScreen()
        let screen = harness.sut.step

        await harness.sut.send(.submitPassword(password))
        await harness.sut.send(.continueWithoutPassword)

        #expect(harness.sut.step == screen)
        #expect(!harness.client.calls.contains(.confirmSignup))
    }

    // MARK: Two identifiers

    @Test func bothRequired_askForThePassword_afterTheSecondCode() async throws {
        let harness = SignupHarness.withPassword(.bothRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        #expect(harness.passwordStep == nil, "the phone comes first")
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))

        let step = try #require(harness.passwordStep)
        #expect(step.account == email, "named after the first identifier")
        #expect(harness.sut.verifiedNotice?.kind == .phone, "the password screen says the phone's code was accepted")

        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
        #expect(harness.confirmedPasswords == [password])
    }

    @Test func anOptionalPhoneLeftEmpty_asksForThePassword_rightAfterTheEmail() async throws {
        let harness = SignupHarness.withPassword(.emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email]))
        await harness.sut.send(.submitCode("111111"))

        #expect(try #require(harness.passwordStep).account == email)
        await harness.sut.send(.submitPassword(password))
        #expect(harness.sut.step == .authenticated)
    }

    @Test func anOptionalPhoneEntered_isVerifiedBeforeThePassword() async throws {
        let harness = SignupHarness.withPassword(.emailRequiredPhoneOptional)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("222222"))

        #expect(try #require(harness.passwordStep).account == email)
    }

    @Test func aRequiredPhoneFirst_namesThePhone() async throws {
        let harness = SignupHarness.withPassword(.emailOptionalPhoneRequired)
        await harness.sut.send(.start)
        await harness.sut.send(.submitForm([phone]))
        await harness.sut.send(.chooseDelivery(.text))
        await harness.sut.send(.submitCode("111111"))

        #expect(try #require(harness.passwordStep).account == phone)
    }
}

/// Where the sign-up reads the password from: the offer says whether one follows, the confirmation says its rules.
@Suite struct SignupPasswordModelTests {

    @Test func theOffer_saysWhetherAPasswordFollows() {
        let identifiers = [SignupIdentifier(type: .email, isRequired: true)]
        func password(_ requirement: CredentialRequirement) -> SignupCredentialRequirement? {
            SignupOffer(in: [.signup(identifiers: identifiers, passwordRequirement: requirement,
                                     passkeyRequirement: .none)])?.roles.password
        }
        #expect(password(.required) == .required)
        #expect(password(.optional) == .optional)
        #expect(password(.none) == SignupCredentialRequirement.none)
    }

    @Test func theConfirmation_carriesTheRules() {
        let password = SignupPassword(isRequired: false,
                                      complexity: SignupPasswordComplexity(minLength: 8, characterTypes: [.number]))
        #expect(SignupMenu([.identifyPhone, .confirmSignup(password: password, passkey: nil)]).password
                == SignupPasswordRules(minLength: 8, characterTypes: [.number], isRequired: false))
        #expect(SignupMenu([.confirmSignup(password: nil, passkey: nil)]).password == nil)
        #expect(SignupMenu([.identifyEmail]).password == nil)
    }

    @Test func passwordFailures_stayOrEnd_asTheServerSays() {
        #expect(!SignupFailure.invalidPassword.endsSignup)
        #expect(!SignupFailure.passwordRequired.endsSignup)
        #expect(SignupFailure.passwordNotAccepted.endsSignup)
        #expect(SignupFailure.passwordLeaked.endsSignup)
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "invalid_password")) == .invalidPassword)
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "password_required")) == .passwordRequired)
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "password_not_accepted"))
                == .passwordNotAccepted)
        #expect(SignupFailure(EmbeddedAuthFixtures.terminal("access_denied", description: "password_leaked"))
                == .passwordLeaked)
    }

    /// The reasons Auth0.swift 4.0.0-beta.6 added for a sign-up that stays open, and the one this flow can't answer.
    @Test func theBetaSixSignupReasons_areReadByTheirOwnFailure() {
        #expect(!SignupFailure.passwordInBreach.endsSignup)
        #expect(!SignupFailure.rejectedByAction(serverText: nil).endsSignup)
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "password_leaked")) == .passwordInBreach)
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "validation_error"))
                == .rejectedByAction(serverText: nil))
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "invalid_phone")) == .invalidPhone)
        // No custom fields are sent, so there is nothing fewer to send: it ends.
        #expect(SignupFailure(EmbeddedAuthFixtures.needs([], subReason: "custom_fields_max_size_exceeded"))
                == .ended)
    }
}
