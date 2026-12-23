@testable import Auth0UniversalComponents
import Testing

@Suite
struct TotpEnrollmentMachineTests {

    private let key = TotpEnrollmentKey(uri: "otpauth://totp/A:b?secret=S", secret: "S", issuer: "A", accountName: "b")

    private func run(_ events: [TotpEnrollmentEvent], from state: TotpEnrollmentState = TotpEnrollmentState())
        -> (TotpEnrollmentState, [TotpEnrollmentEffect]) {
        var state = state
        var effects: [TotpEnrollmentEffect] = []
        for event in events {
            (state, effects) = TotpEnrollmentMachine.reduce(state, event)
        }
        return (state, effects)
    }

    @Test func beginning_asksForTheKey_andWaitsWithNothingToShow() {
        let (state, effects) = run([.begin])

        #expect(state.phase == .starting)
        #expect(state.isWaitingForFirstKey)
        #expect(effects == [.requestKey])
    }

    @Test func theKeyThatArrives_isShown() {
        let (state, effects) = run([.begin, .started(key)])

        #expect(state.phase == .showing)
        #expect(state.key == key)
        #expect(effects.isEmpty)
    }

    @Test func theKeyShowsTheQrCodeFirst_thenTheKey_thenTheCode_andCanGoBackToTheQrCode() {
        let (scan, _) = run([.begin, .started(key)])
        #expect(scan.step == .scan)

        let (typing, _) = run([.showKey], from: scan)
        #expect(typing.step == .key)

        let (back, _) = run([.showScan], from: typing)
        #expect(back.step == .scan)

        #expect(run([.proceed], from: scan).0.step == .code, "Continue on the QR code")
        #expect(run([.proceed], from: typing).0.step == .code, "Continue on the key")
    }

    @Test func theKeyIsOnlyOffered_whenTheLinkCarriesOne() {
        let noSecret = TotpEnrollmentKey(uri: "otpauth://totp/A:b", secret: nil, issuer: nil, accountName: nil)

        #expect(run([.begin, .started(noSecret), .showKey]).0.step == .scan)
    }

    @Test func aCodeIsNotTakenBeforeTheCodeSheet() {
        #expect(run([.begin, .started(key), .submit(code: "123456")]).1.isEmpty)
        #expect(run([.begin, .started(key), .showKey, .submit(code: "123456")]).1.isEmpty)
    }

    @Test func theCodeSheetHasNoWayBackToTheQrCode_andStaysWhereItIsAfterAWrongCode() {
        let (code, _) = run([.begin, .started(key), .proceed])
        #expect(run([.showScan, .showKey], from: code).0.step == .code)

        let (rejected, _) = run([.submit(code: "123456"), .confirmed(.rejected)], from: code)
        #expect(rejected.step == .code)
    }

    @Test func navigatingWhileARequestRuns_orBeforeTheKeyIsHere_isIgnored() {
        #expect(run([.begin, .showKey]).0.step == .scan)
        #expect(run([.begin, .started(key), .proceed, .submit(code: "123456"), .showScan]).0.step == .code)
    }

    @Test func aSecondBegin_whileAskingOrShowing_isIgnored() {
        #expect(run([.begin, .begin]).1.isEmpty)
        #expect(run([.begin, .started(key), .begin]).1.isEmpty)
    }

    @Test func aKeyThatArrivesWithoutAsking_orAfterTheUserLeft_isIgnored() {
        #expect(run([.started(key)]).0.phase == .idle)
        #expect(run([.begin, .deactivate, .started(key)]).0.phase == .starting)
    }

    @Test func aLostConnectionAskingForTheKey_keepsTheSheet_andTryAgainAsksAgain() {
        let (failed, none) = run([.begin, .startFailed(.network)])
        #expect(failed.phase == .idle)
        #expect(failed.startFailed)
        #expect(!failed.isWaitingForFirstKey)
        #expect(failed.requestError == .network)
        #expect(none.isEmpty)

        let (retrying, effects) = run([.begin], from: failed)
        #expect(effects == [.requestKey])
        #expect(!retrying.isWaitingForFirstKey, "the sheet stays up, its button spinning")
        #expect(retrying.requestError == nil)
    }

    @Test func anyOtherFailureAskingForTheKey_endsTheFactor() {
        let (state, effects) = run([.begin, .startFailed(.tokenInvalid)])

        #expect(state.phase == .finished)
        #expect(effects == [.report(.failed(.tokenInvalid))])
    }

    @Test(arguments: ["", "12345", "1234567", "12 456", "12345a", "١٢٣٤٥٦"])
    func aCodeThatIsNotSixAsciiDigits_isNeverSent(code: String) {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: code)])

        #expect(state.phase == .showing)
        #expect(effects.isEmpty)
    }

    @Test func aGoodCode_isSent_andLocksTheSheet() {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456")])

        #expect(state.phase == .confirming)
        #expect(state.isBusy)
        #expect(!state.canLeave)
        #expect(effects == [.confirm(code: "123456")])
    }

    @Test func aSecondCode_whileOneIsBeingChecked_isIgnored() {
        #expect(run([.begin, .started(key), .proceed, .submit(code: "123456"), .submit(code: "654321")]).1.isEmpty)
    }

    @Test func aWrongCode_keepsTheKey_andShowsTheRejection() {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456"), .confirmed(.rejected)])

        #expect(state.phase == .showing)
        #expect(state.isCodeRejected)
        #expect(state.key == key)
        #expect(effects.isEmpty)
    }

    @Test func theNextCode_clearsTheRejection() {
        let (state, _) = run([.begin, .started(key), .proceed, .submit(code: "123456"), .confirmed(.rejected),
                              .submit(code: "654321")])

        #expect(!state.isCodeRejected)
    }

    @Test func anAcceptedCode_completes_evenAfterTheUserMovedOn() {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456"), .deactivate,
                                    .confirmed(.verified)])

        #expect(state.phase == .finished)
        #expect(effects == [.report(.completed)])
    }

    @Test func anAcceptedCode_thatAsksForMore_handsOverTheOffers() {
        let more = [MfaFactorOffer(id: "recovery_code_enrollment:0", factor: .recoveryCodeEnrollment, label: nil)]

        let (_, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456"),
                                .confirmed(.anotherFactor(more))])

        #expect(effects == [.report(.anotherFactor(more))])
    }

    @Test func aLostConnectionCheckingTheCode_keepsTheSheet_andTheKey() {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456"), .confirmFailed(.network)])

        #expect(state.phase == .showing)
        #expect(state.requestError == .network)
        #expect(state.key == key)
        #expect(effects.isEmpty)
    }

    @Test func anyOtherFailureCheckingTheCode_endsTheFactor() {
        let (state, effects) = run([.begin, .started(key), .proceed, .submit(code: "123456"),
                                    .confirmFailed(.tooManyAttempts)])

        #expect(state.phase == .finished)
        #expect(effects == [.report(.failed(.tooManyAttempts))])
    }

    @Test func nothingChangesAnAnswerThatNoRequestWaitsFor() {
        #expect(run([.confirmed(.verified)]).1.isEmpty)
        #expect(run([.begin, .started(key), .confirmFailed(.network)]).1.isEmpty)
    }
}
