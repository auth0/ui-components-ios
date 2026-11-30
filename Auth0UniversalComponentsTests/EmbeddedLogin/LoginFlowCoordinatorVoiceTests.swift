@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// A number that takes both texts and calls asks how the code should reach it, before anything is sent. A number that
/// takes only calls is called at once.
@Suite
@MainActor
struct LoginFlowCoordinatorVoiceTests {

    private let phone = "+14233530900"
    private let masked = "(4**)***-*900"
    private let both = DeliveryChoice(destination: "(4**)***-*900", ways: [.text, .voice])

    private func coordinator(
        choosing choice: DeliveryChoice? = nil,
        offering outcome: IdentifierOutcome = .codeOffered(canUsePassword: false)
    ) -> (LoginFlowCoordinator, ScriptedAuthInteractor) {
        let interactor = ScriptedAuthInteractor(
            discover: .success([.phoneOTP(connection: "c")]), startOTP: .success(()),
            verifyOTP: .success(.authenticated))
        interactor.startOTPSentTo = masked
        interactor.deliveryChoiceResult = choice
        interactor.identifyResult = .success(outcome)
        return (LoginFlowCoordinator(interactor: interactor), interactor)
    }

    /// Starts the sign-in and submits the number.
    private func submitted(_ sut: LoginFlowCoordinator) async {
        await sut.send(.start)
        await sut.send(.submitIdentifier(.phone(phone)))
    }

    private func startOTPs(_ interactor: ScriptedAuthInteractor) -> [CodeDelivery?] {
        interactor.receivedRequests.compactMap {
            if case let .startOTP(_, _, method) = $0 { return .some(method) } else { return nil }
        }
    }

    private var chooser: LoginStep {
        .chooseCodeDelivery(identifier: .phone(phone), choice: both)
    }

    // MARK: Asking

    @Test func aNumberThatTakesBoth_isAskedHowToGetTheCode_andNothingIsSent() async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)

        #expect(sut.step == chooser)
        #expect(startOTPs(interactor).isEmpty, "the user hasn't chosen yet")
        #expect(sut.codeAvailableAt(for: .phone(phone)) == nil, "no code, so nothing to wait out")
    }

    // MARK: Choosing

    @Test(arguments: [CodeDelivery.text, .voice])
    func continuing_sendsTheCodeTheWayChosen(_ method: CodeDelivery) async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)

        await sut.send(.chooseCodeDelivery(method))

        #expect(startOTPs(interactor) == [method])
        #expect(sut.step == .collectOTPCode(identifier: .phone(phone), sentTo: masked, method: method))
        #expect(sut.codeAvailableAt(for: .phone(phone)) != nil, "the wait before another starts now")
    }

    /// The server listing a number's one way is not a reason to ask: the code is sent, and the password screen's
    /// button can say how.
    @Test(arguments: [CodeDelivery.text, .voice])
    func aNumberWithOneWay_isSentItsCodeAtOnce(_ way: CodeDelivery) async {
        let (sut, interactor) = coordinator(choosing: DeliveryChoice(destination: masked, ways: [way]))
        await submitted(sut)

        #expect(startOTPs(interactor) == [nil])
        #expect(sut.usualCodeMethod == way)
        #expect(sut.step == .collectOTPCode(identifier: .phone(phone), sentTo: masked, method: way))
    }

    @Test func choosing_outsideTheDeliveryScreen_isIgnored() async {
        let (sut, interactor) = coordinator(choosing: both)
        await sut.send(.start)
        await sut.send(.chooseCodeDelivery(.voice))

        #expect(startOTPs(interactor).isEmpty)
        #expect(sut.step == .collectOTPIdentifier(.phone))
    }

    @Test func aCodeThatCouldntBeSent_returnsToTheNumber_withTheReason() async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)
        interactor.startOTPResult = .failure(AuthFailure.codeNotSent)

        await sut.send(.chooseCodeDelivery(.voice))

        #expect(sut.step == .collectOTPIdentifier(.phone))
        #expect(sut.inputError == .codeNotSent)
    }

    // MARK: After the code is sent

    @Test func resend_repeatsTheWayTheCodeWasSent() async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)
        await sut.send(.chooseCodeDelivery(.voice))
        await sut.resendOTP()

        #expect(startOTPs(interactor) == [.voice, .voice])
    }

    // MARK: Back

    /// Back from the code returns to the choice, so another way can be picked; Back from the choice returns to the
    /// number.
    @Test func back_fromTheCode_returnsToTheChoice_andFromThereToTheNumber() async {
        let (sut, _) = coordinator(choosing: both)
        await submitted(sut)
        await sut.send(.chooseCodeDelivery(.text))

        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == chooser)

        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .collectOTPIdentifier(.phone))
        #expect(sut.enteredIdentifier == .phone(phone), "the number is still filled in")
    }

    @Test func back_fromTheCode_ofANumberWithNothingToChoose_returnsToTheNumber() async {
        let (sut, _) = coordinator()
        await submitted(sut)

        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .collectOTPIdentifier(.phone))
    }

    @Test func aNewNumber_isNotOfferedTheLastOnesChoice() async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)
        sut.goBack()
        interactor.deliveryChoiceResult = nil

        await sut.send(.submitIdentifier(.phone("+14155550123")))

        #expect(sut.step == .collectOTPCode(identifier: .phone("+14155550123"), sentTo: masked))
        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .collectOTPIdentifier(.phone), "not the other number's choice")
    }

    // MARK: In flight

    @Test func whileTheCodeIsBeingSent_theDeliveryScreenStays() async {
        let (sut, interactor) = coordinator(choosing: both, offering: .codeOffered(canUsePassword: true))
        await submitted(sut)
        interactor.held = [.startOTP]
        let task = Task { await sut.send(.chooseCodeDelivery(.voice)) }
        await interactor.waitUntilHeld(.startOTP)

        #expect(sut.step == .loading)
        #expect(sut.displayedStep == .chooseCodeDelivery(identifier: .phone(phone), choice: both,
                                                         canUsePassword: true),
                "with its password button, so the screen keeps its shape and shows progress in Continue")
        interactor.release(.startOTP)
        await task.value
    }

    // MARK: A password first

    /// "Text me a code" on the password screen is a text: nothing is asked, so Back from the code isn't to a choice
    /// the user never saw.
    @Test func textMeACode_fromThePasswordScreen_isNotAskedHow() async {
        let (sut, interactor) = coordinator(choosing: both, offering: .passwordOffered(canSendCode: true))
        await submitted(sut)
        #expect(sut.step == .collectPassword(identifier: .phone(phone), canSendCode: true))

        await sut.send(.sendCodeInstead)
        #expect(startOTPs(interactor) == [nil])
        #expect(sut.step == .collectOTPCode(identifier: .phone(phone), sentTo: masked, canUsePassword: true))

        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .collectOTPIdentifier(.phone))
    }

    /// The code button on the password screen says how the code will go.
    @Test(arguments: [CodeDelivery.text, .voice])
    func theCodeButton_onThePasswordScreen_knowsHowTheCodeGoes(_ way: CodeDelivery) async {
        let (sut, _) = coordinator(choosing: DeliveryChoice(destination: masked, ways: [way]),
                                   offering: .passwordOffered(canSendCode: true))
        await submitted(sut)

        #expect(sut.step == .collectPassword(identifier: .phone(phone), canSendCode: true))
        #expect(sut.usualCodeMethod == way)
    }

    /// A rate limit leaves the password screen where it was, and its button still says how the code goes.
    @Test func theCodeButton_afterARateLimit_stillKnowsHowTheCodeGoes() async {
        let (sut, interactor) = coordinator(choosing: DeliveryChoice(destination: masked, ways: [.voice]),
                                            offering: .passwordOffered(canSendCode: true))
        await submitted(sut)
        interactor.startOTPResult = .failure(AuthFailure.tooManyAttempts)

        await sut.send(.sendCodeInstead)

        #expect(sut.step == .collectPassword(identifier: .phone(phone), canSendCode: true))
        #expect(sut.usualCodeMethod == .voice)
    }

    @Test func anEmail_hasNoCodeMethod() async {
        let (sut, _) = coordinator(choosing: both, offering: .passwordOffered(canSendCode: true))
        await sut.send(.start)
        await sut.send(.submitIdentifier(.email("sarah.doe@atko.email")))

        #expect(sut.usualCodeMethod == nil)
    }

    // MARK: A password also on offer

    /// The password stays on offer through the choice, the code, and Back to the choice.
    @Test func thePassword_staysOnOffer_afterChoosing_andBackToTheChoice() async {
        let (sut, _) = coordinator(choosing: both, offering: .codeOffered(canUsePassword: true))
        await submitted(sut)
        await sut.send(.chooseCodeDelivery(.text))
        #expect(sut.canUsePassword)

        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == .chooseCodeDelivery(identifier: .phone(phone), choice: both, canUsePassword: true))

        await sut.send(.chooseCodeDelivery(.voice))
        await sut.send(.usePasswordInstead)
        #expect(sut.step == .collectPassword(identifier: .phone(phone), canSendCode: true))
    }

    @Test func theDeliveryScreen_offersThePasswordToo() async {
        let (sut, _) = coordinator(choosing: both, offering: .codeOffered(canUsePassword: true))
        await submitted(sut)

        #expect(sut.step == .chooseCodeDelivery(identifier: .phone(phone), choice: both, canUsePassword: true))
    }

    @Test func thePassword_canBeChosenFromTheDeliveryScreen() async {
        let (sut, interactor) = coordinator(choosing: both, offering: .codeOffered(canUsePassword: true))
        await submitted(sut)

        await sut.send(.usePasswordInstead)

        #expect(sut.step == .collectPassword(identifier: .phone(phone), canSendCode: true))
        #expect(startOTPs(interactor).isEmpty, "no code was sent to get to the password")
    }

    @Test func thePassword_isNotOfferedWhenTheServerDidNot() async {
        let (sut, interactor) = coordinator(choosing: both)
        await submitted(sut)
        await sut.send(.usePasswordInstead)

        #expect(sut.step == chooser)
        #expect(interactor.receivedRequests.filter { if case .identify = $0 { true } else { false } }.count == 1)
    }

    // MARK: Against a server that ends the sign-in

    /// The SDK ends the sign-in on a rate limit, so the next Continue must open a new one rather than reuse it.
    private func againstASessionAwareServer(_ client: SessionAwareEmbeddedAuthClient) async -> LoginFlowCoordinator {
        typealias Fix = EmbeddedAuthFixtures
        client.scripted.authorizeResults = Array(repeating: Fix.needs([Fix.identifyPhone]), count: 3)
        client.scripted.identifyResults = Array(repeating: Fix.needs([Fix.challengePhone()]), count: 3)
        let interactor = Auth0EmbeddedAuthInteractor(client: client, credentialsDelivery: StubCredentialsDelivery(),
                                                     connection: "db")
        let sut = LoginFlowCoordinator(interactor: interactor)
        await sut.send(.start)
        await sut.send(.submitIdentifier(.phone(phone)))
        return sut
    }

    @Test func continuing_afterARateLimit_opensANewSignIn() async {
        typealias Fix = EmbeddedAuthFixtures
        let client = SessionAwareEmbeddedAuthClient()
        let sut = await againstASessionAwareServer(client)
        client.scripted.challengePhoneResults = [Fix.rateLimited, Fix.needs([Fix.verifySMS])]

        await sut.send(.chooseCodeDelivery(.text))
        #expect(sut.step == chooser, "the choice is still there to try again")
        #expect(sut.inputError == .tooManyAttempts)

        await sut.send(.chooseCodeDelivery(.text))
        #expect(sut.codeMethod == .text)
        #expect(client.calls == [
            .authorize(connection: "db"), .identify(phone, type: .phone),
            .challengePhone(index: 0, deliveryMethod: .text),
            .authorize(connection: "db"), .identify(phone, type: .phone),
            .challengePhone(index: 0, deliveryMethod: .text)
        ])
    }

    @Test func resend_ofACall_callsAgain_onANewSignIn() async {
        typealias Fix = EmbeddedAuthFixtures
        let client = SessionAwareEmbeddedAuthClient()
        let sut = await againstASessionAwareServer(client)
        client.scripted.challengePhoneResults = [Fix.needs([Fix.verifyVoice]), Fix.needs([Fix.verifyVoice])]

        await sut.send(.chooseCodeDelivery(.voice))
        await sut.resendOTP()

        #expect(sut.codeMethod == .voice)
        #expect(client.calls.suffix(3) == [
            .authorize(connection: "db"), .identify(phone, type: .phone),
            .challengePhone(index: 0, deliveryMethod: .voice)
        ], "the same way again, not the usual one")
    }

    @Test func backToTheChoice_thenTheOtherWay_opensANewSignIn() async {
        typealias Fix = EmbeddedAuthFixtures
        let client = SessionAwareEmbeddedAuthClient()
        let sut = await againstASessionAwareServer(client)
        client.scripted.challengePhoneResults = [Fix.needs([Fix.verifySMS]), Fix.needs([Fix.verifyVoice])]

        await sut.send(.chooseCodeDelivery(.text))
        #expect(sut.goBack() == .movedBack)
        #expect(sut.step == chooser)
        await sut.send(.chooseCodeDelivery(.voice))

        #expect(sut.codeMethod == .voice)
        #expect(client.calls.suffix(3) == [
            .authorize(connection: "db"), .identify(phone, type: .phone),
            .challengePhone(index: 0, deliveryMethod: .voice)
        ])
    }
}
