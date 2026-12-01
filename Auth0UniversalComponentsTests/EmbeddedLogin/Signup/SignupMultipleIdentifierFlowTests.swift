import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The sign-up with an email and a phone number, from the coordinator down to the SDK's calls, over
/// `SessionAwareEmbeddedAuthClient`: the lists the server sends are replayed step by step, so a request sent too early
/// or twice shows in the calls.
@MainActor
@Suite struct SignupMultipleIdentifierFlowTests {

    typealias Fixtures = EmbeddedAuthFixtures
    private let email = SignupHarness.email
    private let phone = SignupHarness.phone
    private let otherEmail = SignupIdentifierValue(kind: .email, value: "sarah@example.com")
    private let otherPhone = SignupIdentifierValue(kind: .phone, value: "+15559876543")

    private static let phoneIdentify = SignupHarness.phoneIdentify
    private static let emailIdentify = SignupHarness.emailIdentify

    // MARK: Both required

    @Test func bothRequired_runFromTheFormToACreatedAccount_withoutATapBetweenTheCodes() async {
        let harness = await SignupHarness.opened(.bothRequired)
        let sut = harness.sut

        #expect(fields(harness).map(\.kind) == [.email, .phone])
        #expect(fields(harness).map(\.isRequired) == [true, true])

        await sut.send(.submitForm([phone, email]))
        #expect(codeStep(harness)?.identifier == email, "the email goes first, whatever order the form hands them in")
        #expect(codeStep(harness)?.canSkip == false)
        #expect(calls(harness).last == .challengeEmail(index: 1),
                "the phone isn't sent while the email's code is on its way")

        await sut.send(.submitCode("111111"))
        guard case let .chooseDelivery(choice) = sut.step else { Issue.record("\(sut.step)"); return }
        #expect(choice.identifier == phone, "the held number is sent as soon as the email is verified")
        #expect(harness.delivered.credentials.isEmpty)

        await sut.send(.chooseDelivery(.text))
        #expect(codeStep(harness)?.identifier == phone)
        #expect(codeStep(harness)?.canSkip == false)

        await sut.send(.submitCode("222222"))
        #expect(sut.step == .authenticated, "the account is created as soon as the last code is verified")
        #expect(harness.delivered.credentials.count == 1)
        #expect(calls(harness) == [
            .authorize(connection: "db"), .signup,
            Self.emailIdentify, .challengeEmail(index: 1), .verifyOtp(code: "111111", type: .oob),
            Self.phoneIdentify, .challengePhone(index: 1, deliveryMethod: .text),
            .verifyOtp(code: "222222", type: .oob), .confirmSignup
        ])
    }

    /// The server offers to create the account here, so what holds Skip for now back is that the email is required.
    @Test func aRequiredIdentifier_neverOffersSkipForNow_andSkipIsIgnored() async {
        let harness = await SignupHarness.opened(.emailRequiredPhoneOptional)
        harness.client.scripted.identifyResults[0] = Fixtures.needs([Fixtures.challengeEmail, Fixtures.identifyEmail,
                                                                     Fixtures.identifyPhone, Fixtures.confirmSignup])
        await harness.sut.send(.submitForm([email]))
        let screen = harness.sut.step
        #expect(codeStep(harness)?.canSkip == false)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == screen)
        #expect(!calls(harness).contains(.confirmSignup))
    }

    // MARK: One required, one optional

    @Test func anOptionalPhoneLeftEmpty_createsTheAccountRightAfterTheEmail() async {
        let harness = await SignupHarness.opened(.emailRequiredPhoneOptional)
        #expect(fields(harness).map(\.isRequired) == [true, false])

        await harness.sut.send(.submitForm([email, SignupIdentifierValue(kind: .phone, value: "")]))
        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.step == .authenticated)
        #expect(calls(harness) == [
            .authorize(connection: "db"), .signup, Self.emailIdentify, .challengeEmail(index: 1),
            .verifyOtp(code: "111111", type: .oob), .confirmSignup
        ])
    }

    @Test func anOptionalPhone_canBeSkippedOnItsCodeScreen_andTheAccountIsCreated() async {
        let harness = await SignupHarness.opened(.emailRequiredPhoneOptional)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        #expect(codeStep(harness)?.identifier == phone)
        #expect(codeStep(harness)?.canSkip == true)

        await harness.sut.send(.skip)

        #expect(harness.sut.step == .authenticated)
        #expect(harness.delivered.credentials.count == 1)
        #expect(calls(harness).last == .confirmSignup)
        #expect(calls(harness).filter { if case .verifyOtp = $0 { return true } else { return false } }.count == 1,
                "the number was never verified")
    }

    @Test func anOptionalPhone_thatIsVerified_createsTheAccount() async {
        let harness = await SignupHarness.opened(.emailRequiredPhoneOptional)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        #expect(harness.sut.step == .authenticated)
        #expect(calls(harness).suffix(2) == [.verifyOtp(code: "222222", type: .oob), .confirmSignup])
    }

    @Test func anOptionalEmail_withARequiredPhone_startsWithThePhone() async {
        let harness = await SignupHarness.opened(.emailOptionalPhoneRequired)
        #expect(fields(harness).map(\.kind) == [.email, .phone], "the form keeps the kinds' own order")
        #expect(fields(harness).map(\.isRequired) == [false, true])

        await harness.sut.send(.submitForm([email, phone]))
        guard case let .chooseDelivery(choice) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(choice.identifier == phone)
        await harness.sut.send(.chooseDelivery(.text))
        #expect(codeStep(harness)?.canSkip == false, "a required identifier is never skipped")

        await harness.sut.send(.submitCode("111111"))
        #expect(codeStep(harness)?.identifier == email, "the optional email follows, sent without a tap")
        #expect(codeStep(harness)?.canSkip == true)
        #expect(calls(harness).contains(Self.emailIdentify))

        await harness.sut.send(.skip)
        #expect(harness.sut.step == .authenticated)
    }

    // MARK: Edit and Back

    @Test func editingOnlyThePhone_afterTheEmailCode_sendsNothingForTheEmail() async {
        let harness = await SignupHarness.opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        let emailCode = harness.sut.step
        let sentSoFar = calls(harness)

        #expect(harness.sut.goBack() == .movedBack)
        #expect(fields(harness).map(\.value) == [email.value, phone.value])
        await harness.sut.send(.submitForm([email, otherPhone]))

        #expect(harness.sut.step == emailCode, "straight back to the code it was waiting on")
        #expect(calls(harness) == sentSoFar, "nothing is sent: it would cancel the email's own code")

        await harness.sut.send(.submitCode("111111"))
        #expect(calls(harness).contains(.identify("+15559876543", type: .phone)), "the new number is the one sent")
    }

    @Test func editingTheEmail_sendsTheNewOne_andHoldsThePhone() async {
        let harness = await SignupHarness.opened(.bothRequired)
        let script = harness.client.scripted
        script.identifyResults.insert(Fixtures.needs([Fixtures.challengeEmail, Fixtures.identifyEmail,
                                                      Fixtures.identifyPhone]), at: 1)
        script.challengeEmailResults.insert(Fixtures.needs([Fixtures.verifyEmail, Fixtures.challengeEmail,
                                                            Fixtures.identifyEmail, Fixtures.identifyPhone]), at: 1)
        await harness.sut.send(.submitForm([email, phone]))
        harness.sut.goBack()

        await harness.sut.send(.submitForm([otherEmail, phone]))

        #expect(codeStep(harness)?.identifier == otherEmail)
        #expect(calls(harness).filter { if case .identify = $0 { return true } else { return false } }
                == [Self.emailIdentify, .identify("sarah@example.com", type: .email)])
        #expect(!calls(harness).contains(Self.phoneIdentify), "the phone waits for the email")
    }

    @Test func back_fromThePhoneCode_returnsToTheForm_withTheEmailReadOnly() async {
        let harness = await SignupHarness.opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        #expect(harness.sut.goBack() == .movedBack)

        let form = fields(harness)
        #expect(form.map(\.isLocked) == [true, false])
        #expect(form.map(\.value) == [email.value, phone.value])
        #expect(harness.sut.goBack() == .exitFlow, "from the form, Back leaves the flow")
    }

    @Test func back_fromTheDeliveryChoice_returnsToTheForm() async {
        let harness = await SignupHarness.opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))

        #expect(harness.sut.goBack() == .movedBack)

        #expect(fields(harness).map(\.isLocked) == [true, false])
    }

    @Test func aVerifiedEmail_isNeverSentAgain_whenThePhoneIsEdited() async {
        let harness = await SignupHarness.opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))
        harness.sut.goBack()
        let script = harness.client.scripted
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone)
        script.identifyResults = [Fixtures.needs([challenge, Fixtures.identifyPhone])]
        script.challengePhoneResults = [Fixtures.needs([Fixtures.verifySMS, challenge, Fixtures.identifyPhone])]

        await harness.sut.send(.submitForm([email, otherPhone]))
        await harness.sut.send(.chooseDelivery(.voice))

        let identifies = calls(harness).filter { if case .identify = $0 { return true } else { return false } }
        #expect(identifies == [Self.emailIdentify, Self.phoneIdentify, .identify("+15559876543", type: .phone)])
        #expect(calls(harness).last == .challengePhone(index: 1, deliveryMethod: .voice))
    }

    // MARK: A held number the server turns down

    @Test func aHeldPhoneTheServerRejects_returnsToTheForm_withTheErrorOnThePhone() async {
        let harness = await SignupHarness.opened(.bothRequired)
        let script = harness.client.scripted
        script.identifyResults[1] = Fixtures.needs([Fixtures.identifyPhone], subReason: "invalid_phone")
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))

        let form = fields(harness)
        #expect(form.map(\.isLocked) == [true, false], "the verified email is read-only")
        #expect(form.map(\.error) == [nil, .invalidPhone])
        #expect(form.map(\.value) == [email.value, phone.value])
        #expect(harness.sut.inputError == nil)

        // The next number is accepted, and the email isn't sent again.
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone)
        script.identifyResults = [Fixtures.needs([challenge, Fixtures.identifyPhone])]
        await harness.sut.send(.submitForm([email, otherPhone]))
        guard case let .chooseDelivery(choice) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(choice.identifier == otherPhone)
        #expect(calls(harness).filter { $0 == Self.emailIdentify }.count == 1)
    }

    @Test func aFirstIdentifierTheServerRejects_staysOnTheForm_withTheMessage() async {
        let harness = await SignupHarness.opened(.bothRequired)
        harness.client.scripted.identifyResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone],
                                                                 subReason: "invalid_email")]

        await harness.sut.send(.submitForm([email, phone]))

        #expect(fields(harness).map(\.kind) == [.email, .phone])
        #expect(fields(harness).map(\.error) == [.invalidEmail, nil], "the word is on the form, under the field")
        #expect(harness.sut.entered == email)
    }

    // MARK: A lost connection and a lost code

    @Test func aLostConnectionAtConfirm_isRetriedWithoutAskingForTheCodeAgain() async {
        let harness = await SignupHarness.opened(.bothRequired)
        harness.client.scripted.confirmSignupResults = [.failure(Fixtures.network), .success(Credentials())]
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        #expect(harness.sut.step == .authenticated)
        #expect(calls(harness).filter { $0 == .confirmSignup }.count == 2)
        #expect(calls(harness).filter { if case .verifyOtp = $0 { return true } else { return false } }.count == 2)
    }

    @Test func aLostConnectionSendingTheHeldPhone_isRetriedFromTheVerifiedEmail() async {
        let harness = await SignupHarness.opened(.bothRequired)
        let script = harness.client.scripted
        let challenge = Fixtures.challengePhone(index: 1, masked: SignupHarness.maskedPhone)
        script.identifyResults.insert(Fixtures.network, at: 1)
        script.identifyResults.append(Fixtures.needs([challenge, Fixtures.identifyPhone]))
        await harness.sut.send(.submitForm([email, phone]))

        await harness.sut.send(.submitCode("111111"))
        guard case .failed(_, canRetry: true) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }

        await harness.sut.send(.retry)

        guard case let .chooseDelivery(choice) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return }
        #expect(choice.identifier == phone)
        #expect(calls(harness).filter { if case .verifyOtp = $0 { return true } else { return false } }.count == 1,
                "the email's code isn't asked for again")
    }

    @Test func anExpiredPhoneCode_afterTheEmailIsVerified_endsTheSignup() async {
        let harness = await SignupHarness.opened(.bothRequired)
        harness.client.scripted.verifyOtpResults[1] = .failure(Fixtures.terminal("access_denied",
                                                                                 description: "challenge_expired"))
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        await harness.sut.send(.chooseDelivery(.text))

        await harness.sut.send(.submitCode("222222"))

        // A new code would start the sign-up over, and lose the verified email.
        guard case let .failed(message, canRetry: false) = harness.sut.step else {
            Issue.record("\(harness.sut.step)")
            return
        }
        #expect(message == "This code has expired. Please start again.")
    }

    // MARK: One identifier

    @Test func aSingleIdentifierSignup_keepsItsEntry_andNeverOffersSkip() async {
        let harness = SignupHarness()
        await harness.sut.send(.start)
        #expect(harness.sut.step == .collectIdentifier(.email))

        await harness.sut.send(.submitIdentifier(email))

        #expect(codeStep(harness)?.canSkip == false)
        #expect(harness.sut.goBack() == .movedBack)
        #expect(harness.sut.step == .collectIdentifier(.email))
    }

    @Test func startingOver_afterTheSignupEnds_opensTheFormAgain() async {
        let harness = await SignupHarness.opened(.bothRequired)
        await harness.sut.send(.submitForm([email, phone]))
        await harness.sut.send(.submitCode("111111"))
        harness.client.scripted.authorizeResults = [Fixtures.needs([Fixtures.signup(email: true, phone: true)])]
        harness.client.scripted.signupResults = [Fixtures.needs([Fixtures.identifyEmail, Fixtures.identifyPhone])]

        await harness.sut.send(.restart)

        #expect(fields(harness).map(\.isLocked) == [false, false], "nothing stays verified")
        #expect(fields(harness).map(\.value) == ["", ""])
    }
}

private extension SignupMultipleIdentifierFlowTests {

    private func calls(_ harness: SignupHarness) -> [StubEmbeddedAuthClient.Call] { harness.client.calls }

    /// The form's fields as the screen shows them: what each is, whether it is read-only, and what it says.
    private func fields(_ harness: SignupHarness) -> [SignupFormStep.Field] {
        guard case let .collectForm(form) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return [] }
        return form.fields
    }

    private func codeStep(_ harness: SignupHarness) -> SignupCodeStep? {
        guard case let .collectCode(code) = harness.sut.step else { Issue.record("\(harness.sut.step)"); return nil }
        return code
    }
}
