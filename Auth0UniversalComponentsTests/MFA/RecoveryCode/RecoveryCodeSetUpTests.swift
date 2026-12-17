@testable import Auth0UniversalComponents
import Testing

/// Setting a recovery code up, at the end of an enrollment: the server is asked for the code to save before anything is
/// shown, then it is saved and confirmed like a rotated one.
@MainActor
private final class SettingUpTransport: RecoveryCodeTransport {
    var starts: [Result<String, MfaError>]
    var confirms: [Result<RecoveryCodeConfirmation, MfaError>]
    private(set) var log: [String] = []

    init(start: [Result<String, MfaError>] = [.success("NEWCODE")],
         confirm: [Result<RecoveryCodeConfirmation, MfaError>] = []) {
        starts = start
        confirms = confirm
    }

    func start(while isWanted: () -> Bool) async throws -> String {
        log.append("start")
        return try starts.removeFirst().get()
    }

    func verify(code: String, while isWanted: () -> Bool) async throws -> RecoveryCodeVerification {
        log.append("verify")
        return .rejected
    }

    func confirm(while isWanted: () -> Bool) async throws -> RecoveryCodeConfirmation {
        log.append("confirm")
        return try (confirms.isEmpty ? .success(.verified) : confirms.removeFirst()).get()
    }
}

@Suite
struct RecoveryCodeSetUpMachineTests {

    private func run(_ events: [RecoveryCodeEvent], from state: RecoveryCodeState = RecoveryCodeState())
        -> (RecoveryCodeState, [RecoveryCodeEffect]) {
        var state = state
        var effects: [RecoveryCodeEffect] = []
        for event in events {
            (state, effects) = RecoveryCodeMachine.reduce(state, event)
        }
        return (state, effects)
    }

    @Test func beginning_asksTheServerForTheCode() {
        let (state, effects) = run([.begin])

        #expect(state.phase == .fetching)
        #expect(effects == [.fetch])
    }

    @Test func theCodeThatArrives_isTheOneToSave() {
        let (state, effects) = run([.begin, .fetched(newCode: "NEW")])

        #expect(state.phase == .saving)
        #expect(state.newCode == "NEW")
        #expect(effects.isEmpty)
    }

    @Test func aSecondBegin_orOneAfterTheCodeIsShown_isIgnored() {
        #expect(run([.begin, .begin]).1.isEmpty)
        #expect(run([.begin, .fetched(newCode: "NEW"), .begin]).1.isEmpty)
    }

    @Test func aCodeThatArrivesWithoutAsking_isIgnored() {
        #expect(run([.fetched(newCode: "NEW")]).0.phase == .entering)
    }

    @Test func aLostConnectionWhileAsking_staysRetryable_insteadOfEndingTheSignUp() {
        let (state, effects) = run([.begin, .failed(.network)])

        #expect(state.phase == .entering)
        #expect(state.requestError == .network)
        #expect(state.fetchFailed)
        #expect(state.newCode == nil)
        #expect(effects.isEmpty, "nothing is reported: the sheet says so and asks again")
    }

    @Test func tryingAgain_asksTheServerAgain_andClearsTheError() {
        let (state, effects) = run([.begin, .failed(.network), .begin])

        #expect(state.phase == .fetching)
        #expect(state.requestError == nil)
        #expect(effects == [.fetch])
    }

    @Test func aRetryThatSucceeds_givesTheCodeToSave() {
        let (state, effects) = run([.begin, .failed(.network), .begin, .fetched(newCode: "NEW")])

        #expect(state.phase == .saving)
        #expect(state.newCode == "NEW")
        #expect(state.requestError == nil)
        #expect(effects.isEmpty)
    }

    @Test func aSecondLostConnection_isRetryableToo() {
        let (state, effects) = run([.begin, .failed(.network), .begin, .failed(.network)])

        #expect(state.phase == .entering)
        #expect(state.requestError == .network)
        #expect(effects.isEmpty)
    }

    @Test func aTypedCode_isNotTakenWhileTheSheetAsksForTheCodeToSave() {
        let (state, effects) = run([.begin, .failed(.network), .submit("ABC")])

        #expect(state.phase == .entering)
        #expect(effects.isEmpty, "setting a code up has no field to type in")
    }

    @Test(arguments: [MfaError.tokenInvalid, .tooManyAttempts, .tokenExpired, .unexpected(nil)])
    func anyOtherFailureWhileAsking_stillEndsIt(error: MfaError) {
        let (state, effects) = run([.begin, .failed(error)])

        #expect(state.phase == .finished)
        #expect(effects == [.report(.failed(error))])
    }

    @Test func aFailureOfTheSecondAsk_thatIsNotTheConnection_endsIt() {
        let (state, effects) = run([.begin, .failed(.network), .begin, .failed(.tokenInvalid)])

        #expect(state.phase == .finished)
        #expect(effects == [.report(.failed(.tokenInvalid))])
    }

    @Test func afterTheCodeIsShown_theRestIsAsForARotatedOne() {
        let (state, effects) = run([.begin, .fetched(newCode: "NEW"), .confirm])
        #expect(state.phase == .confirming)
        #expect(effects == [.confirm])

        #expect(run([.begin, .fetched(newCode: "NEW"), .confirm, .confirmed(.verified)]).1
                == [.report(.completed)])
    }
}

@Suite
@MainActor
struct RecoveryCodeSetUpSessionTests {

    private let host = FakeHost()

    private func session(_ transport: SettingUpTransport) -> RecoveryCodeSession {
        let session = RecoveryCodeSession(transport: transport, host: host, isSettingUp: true)
        session.start()
        return session
    }

    private func model(_ session: RecoveryCodeSession) -> RecoveryCodeChallengeModel? {
        session.model as? RecoveryCodeChallengeModel
    }

    @Test func nothingIsShown_untilTheCodeToSaveIsHere_thenItIs() async {
        let transport = SettingUpTransport()
        let sut = session(transport)
        #expect(sut.model == nil, "the Core shows its loading screen meanwhile")

        await eventually { model(sut) != nil }

        #expect(model(sut)?.newCode == "NEWCODE")
        #expect(transport.log == ["start"], "no code was asked for from the user")
    }

    @Test func confirming_completesTheSignIn() async {
        let transport = SettingUpTransport()
        let sut = session(transport)
        await eventually { model(sut) != nil }

        model(sut)?.confirm()
        await eventually { host.events == ["completed"] }

        #expect(transport.log == ["start", "confirm"])
    }

    @Test func whenTheServerAsksForMoreAfterTheConfirmation_theCoreIsToldWhatItAsks() async {
        let more = scriptedOffer("x:0", factor: "x")
        let transport = SettingUpTransport(confirm: [.success(.anotherFactor([more]))])
        let sut = session(transport)
        await eventually { model(sut) != nil }

        model(sut)?.confirm()
        await eventually { host.events == ["menu"] }

        #expect(host.offers == [[more]])
    }

    @Test func aLostConnectionConfirming_keepsTheCodeOnScreen_forAnotherTry() async {
        let transport = SettingUpTransport(confirm: [.failure(.network), .success(.verified)])
        let sut = session(transport)
        await eventually { model(sut) != nil }

        model(sut)?.confirm()
        await eventually { model(sut)?.requestError == .network }
        #expect(model(sut)?.newCode == "NEWCODE")

        model(sut)?.confirm()
        await eventually { host.events == ["completed"] }
    }

    @Test func aLostConnectionAskingForTheCode_showsTheSheetWithTheError_andTryAgainAsksAgain() async {
        let transport = SettingUpTransport(start: [.failure(.network), .success("NEWCODE")])
        let sut = session(transport)

        await eventually { model(sut)?.requestError == .network }
        #expect(model(sut)?.newCode == nil)
        #expect(model(sut)?.isVerifying == false)
        #expect(host.events.isEmpty, "the flow isn't over")

        model(sut)?.retry()
        await eventually { model(sut)?.newCode == "NEWCODE" }

        #expect(model(sut)?.requestError == nil)
        #expect(transport.log == ["start", "start"])
        #expect(host.events.isEmpty)
    }

    @Test func whileTheSecondAskIsInFlight_theSheetStays_withTheButtonBusy() async {
        let transport = SettingUpTransport(start: [.failure(.network), .success("NEWCODE")])
        let sut = session(transport)
        await eventually { model(sut)?.requestError == .network }

        model(sut)?.retry()

        #expect(model(sut)?.isVerifying == true, "the model is still there: the button spins, the screen stays")
        #expect(model(sut)?.requestError == nil)
        await eventually { model(sut)?.newCode == "NEWCODE" }
    }

    @Test func aFailureAskingForTheCode_isReportedToTheCore() async {
        let transport = SettingUpTransport(start: [.failure(.tokenInvalid)])
        let sut = session(transport)

        await eventually { host.events == ["failed"] }

        #expect(host.errors == [.tokenInvalid])
    }

    @Test func tryAgain_doesNothing_whereNoCodeIsBeingSetUp() async {
        let transport = SettingUpTransport()
        let sut = RecoveryCodeSession(transport: transport, host: host)
        sut.start()

        (sut.model as? RecoveryCodeChallengeModel)?.retry()

        #expect(transport.log.isEmpty)
    }

    @Test func theFactor_isTheSameOneWithAnotherName_onASheetThatCantBeSwipedAway() {
        let factor = RecoveryCodeFactor(transport: SettingUpTransport(), settingUp: true)

        #expect(factor.id == .recoveryCodeEnrollment)
        #expect(!factor.isEnrollment, "a single offer starts at once: the server asked for it, the user doesn't choose")
        #expect(factor.presentation == .sheet)
        #expect(RecoveryCodeFactor(transport: SettingUpTransport()).id == .recoveryCode)
        #expect(RecoveryCodeFactor(transport: SettingUpTransport()).presentation == .screen,
                "the one that checks a code the user has fills the screen")
    }
}
