import AuthenticationServices
@testable import Auth0UniversalComponents
import Foundation
import Testing

/// The system passkey sheet's pieces: the request it's given, how its errors read, and that it answers once.
@Suite struct PasskeyAssertionRequestBuilderTests {

    @Test func theRequest_carriesTheOfferAsSent() {
        let challenge = PasskeyChallenge(relyingPartyID: "login.example.com", challenge: Data("c".utf8),
                                         allowedCredentialIDs: [Data([1]), Data([2])], userVerification: .required)
        let request = PasskeyAssertionRequestBuilder.request(for: challenge)

        #expect(request.relyingPartyIdentifier == "login.example.com")
        #expect(request.challenge == Data("c".utf8))
        #expect(request.allowedCredentials.map(\.credentialID) == [Data([1]), Data([2])])
        #expect(request.userVerificationPreference == .required)
    }

    @Test func eachUserVerification_isPassedOn() {
        #expect(PasskeyAssertionRequestBuilder.preference(for: .preferred) == .preferred)
        #expect(PasskeyAssertionRequestBuilder.preference(for: .discouraged) == .discouraged)
    }
}

/// What the sheet's credential means: a passkey, mapped field by field, or anything else, which this flow didn't ask
/// for.
@Suite struct PasskeyCredentialReadingTests {

    struct FakePasskey: SystemPasskeyCredential {
        var credentialID = Data([1])
        var userID: Data! = Data([2])
        var rawClientDataJSON = Data([3])
        var rawAuthenticatorData: Data! = Data([4])
        var signature: Data! = Data([5])
        var isCrossPlatform = false
    }

    @Test func aPasskey_isReadFieldByField() {
        let outcome = PasskeyOutcome.reading(FakePasskey())
        #expect(outcome == .assertion(PasskeyAssertion(credentialID: Data([1]), userID: Data([2]),
                                                       clientDataJSON: Data([3]), authenticatorData: Data([4]),
                                                       signature: Data([5]), attachment: .platform)))
    }

    @Test func aPasskeyFromAnotherDevice_saysSo() {
        guard case let .assertion(assertion) = PasskeyOutcome.reading(FakePasskey(isCrossPlatform: true)) else {
            Issue.record("expected a passkey")
            return
        }
        #expect(assertion.attachment == .crossPlatform)
    }

    @Test func aPasskeyWithoutAUserHandle_isStillReturned_forTheSDKToRefuse() {
        guard case let .assertion(assertion) = PasskeyOutcome.reading(FakePasskey(userID: nil)) else {
            Issue.record("expected a passkey")
            return
        }
        #expect(assertion.userID == nil)
    }

    @Test func anythingButAPasskey_isAFailure() {
        #expect(PasskeyOutcome.reading(ASPasswordCredential(user: "sarah", password: "x")) == .failed)
        #expect(PasskeyOutcome.reading("not a credential") == .failed)
    }
}

@Suite struct PasskeyAuthorizationErrorMapperTests {

    @Test func closingTheSheet_isACancel() {
        #expect(PasskeyAuthorizationErrorMapper.outcome(for: ASAuthorizationError(.canceled)) == .cancelled)
        #expect(PasskeyAuthorizationErrorMapper.debugHint(for: ASAuthorizationError(.canceled)) == nil)
    }

    @Test(arguments: [ASAuthorizationError.Code.failed, .unknown, .invalidResponse, .notHandled])
    func anythingElse_isAFailure(code: ASAuthorizationError.Code) {
        #expect(PasskeyAuthorizationErrorMapper.outcome(for: ASAuthorizationError(code)) == .failed)
        #expect(PasskeyAuthorizationErrorMapper.debugHint(for: ASAuthorizationError(code)) != nil)
    }

    @Test func aMissingDomainAssociation_pointsAtTheSetup() throws {
        let hint = try #require(PasskeyAuthorizationErrorMapper.debugHint(for: ASAuthorizationError(.failed)))
        #expect(hint.contains("1004") && hint.contains("webcredentials") && hint.contains("apple-app-site-association"))
    }

    @Test func anErrorFromElsewhere_isAFailure() {
        #expect(PasskeyAuthorizationErrorMapper.outcome(for: URLError(.notConnectedToInternet)) == .failed)
    }
}

@Suite
@MainActor
struct OneShotContinuationTests {

    @Test func onlyTheFirstAnswer_counts() async {
        var second: Bool?
        let value = await withCheckedContinuation { continuation in
            let once = OneShotContinuation(continuation, fallback: 0)
            once.resume(returning: 1)
            second = once.resume(returning: 2)
        }
        #expect(value == 1)
        #expect(second == false)
    }

    @Test func droppedWithoutAnAnswer_itReturnsTheFallback() async {
        let value = await withCheckedContinuation { continuation in
            _ = OneShotContinuation(continuation, fallback: 7)
        }
        #expect(value == 7)
    }
}

@Suite
@MainActor
struct SystemPasskeyAuthorizerTests {

    /// Never shows anything: the test plays the system's part through the delegate.
    final class SilentController: ASAuthorizationController {
        private(set) var performed = 0
        private(set) var cancelled = 0
        override func performRequests() { performed += 1 }
        override func cancel() { cancelled += 1 }
    }

    private final class Controllers {
        var made: [SilentController] = []
    }

    private func makeSUT() -> (SystemPasskeyAuthorizer, Controllers) {
        let controllers = Controllers()
        let sut = SystemPasskeyAuthorizer(makeController: { requests in
            let controller = SilentController(authorizationRequests: requests)
            controllers.made.append(controller)
            return controller
        }, anchor: { nil })
        return (sut, controllers)
    }

    /// What the sheet returns for `PasskeyFixtures.assertion`.
    static let picked = PasskeyCredentialReadingTests.FakePasskey(
        credentialID: Data([1, 2, 3]), userID: Data([4, 5]), rawClientDataJSON: Data("{}".utf8),
        rawAuthenticatorData: Data([6]), signature: Data([7]))

    /// What the sheet returns for `PasskeyFixtures.registration`.
    struct CreatedPasskey: SystemPasskeyRegistrationCredential {
        var credentialID = Data([9, 8, 7])
        var rawClientDataJSON = Data("{}".utf8)
        var rawAttestationObject: Data? = Data([6, 5])
        var isCrossPlatform = false
    }

    static let signupChallenge = SignupPasskeyChallenge(relyingPartyID: "login.example.com",
                                                        challenge: Data("challenge-1".utf8),
                                                        userID: Data("user-1".utf8),
                                                        userName: "sarah.doe@example.com")

    private func untilShown(_ controllers: Controllers, count: Int = 1) async {
        while controllers.made.count < count || controllers.made[count - 1].performed == 0 { await Task.yield() }
    }

    @Test func anError_endsTheRequest() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)

        sut.authorizationController(controller: controllers.made[0],
                                    didCompleteWithError: ASAuthorizationError(.failed))

        #expect(await request.value == .failed)
    }

    @Test func cancel_closesTheSheet_andAnswersCancelled() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)

        sut.cancel()

        #expect(await request.value == .cancelled)
        #expect(controllers.made[0].cancelled == 1)
    }

    @Test func aNewRequest_closesTheLast_andTheOldSheetAnswersNobody() async {
        let (sut, controllers) = makeSUT()
        let first = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)
        let second = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers, count: 2)

        #expect(await first.value == .cancelled)
        sut.authorizationController(controller: controllers.made[0],
                                    didCompleteWithError: ASAuthorizationError(.failed))
        sut.authorizationController(controller: controllers.made[1],
                                    didCompleteWithError: ASAuthorizationError(.canceled))
        #expect(await second.value == .cancelled, "the late failure from the first sheet was dropped")
    }

    @Test func theController_isWiredToTheAuthorizer() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)

        #expect(controllers.made[0].delegate === sut)
        #expect(controllers.made[0].presentationContextProvider === sut)
        #expect(controllers.made[0].authorizationRequests.count == 1)

        sut.cancel()
        _ = await request.value
    }

    @Test func aPickedPasskey_isTheAnswer_andASecondCallbackChangesNothing() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)

        sut.receive(.credential(Self.picked), from: controllers.made[0])
        sut.receive(.error(ASAuthorizationError(.failed)), from: controllers.made[0])
        sut.authorizationController(controller: controllers.made[0],
                                    didCompleteWithError: ASAuthorizationError(.canceled))

        #expect(await request.value == .assertion(PasskeyFixtures.assertion))
    }

    @Test func afterACancel_theOldSheetsLateError_leavesTheNextRequestsAnswer() async {
        let (sut, controllers) = makeSUT()
        let first = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)
        sut.cancel()
        #expect(await first.value == .cancelled)

        let second = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers, count: 2)
        sut.authorizationController(controller: controllers.made[0],
                                    didCompleteWithError: ASAuthorizationError(.canceled))
        sut.receive(.credential(Self.picked), from: controllers.made[1])

        #expect(await second.value == .assertion(PasskeyFixtures.assertion))
    }

    @Test func noWindowFromTheAnchor_stillGivesTheSheetOne() {
        let (sut, _) = makeSUT()
        let controller = SilentController(
            authorizationRequests: [PasskeyAssertionRequestBuilder.request(for: PasskeyFixtures.challenge)])
        // `makeSUT` gives the authorizer an anchor that finds no window: the sheet still gets one, and nothing crashes.
        _ = sut.presentationAnchor(for: controller)
    }

    // MARK: Creating a passkey

    @Test func aCreatedPasskey_isTheAnswer_andASecondCallbackChangesNothing() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)

        sut.receive(.credential(CreatedPasskey()), from: controllers.made[0])
        sut.receive(.error(ASAuthorizationError(.failed)), from: controllers.made[0])

        #expect(await request.value == .registration(PasskeyFixtures.registration))
    }

    @Test func registration_aCancelledSheet_isACancel_andAnyOtherErrorAFailure() async {
        let (sut, controllers) = makeSUT()
        let closed = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)
        sut.authorizationController(controller: controllers.made[0],
                                    didCompleteWithError: ASAuthorizationError(.canceled))
        #expect(await closed.value == .cancelled)

        let failed = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers, count: 2)
        sut.authorizationController(controller: controllers.made[1],
                                    didCompleteWithError: ASAuthorizationError(.failed))
        #expect(await failed.value == .failed)
    }

    @Test func aCancelledSignInTask_leavesTheSheetUp_asBefore() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers)

        request.cancel()
        for _ in 0..<5 { await Task.yield() }

        #expect(controllers.made[0].cancelled == 0, "only cancel() closes the sign-in sheet")
        sut.receive(.credential(Self.picked), from: controllers.made[0])
        #expect(await request.value == .assertion(PasskeyFixtures.assertion))
    }

    @Test func aCancelledRequest_closesTheSheet_andAnswersCancelled() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)

        request.cancel()

        #expect(await request.value == .cancelled)
        #expect(controllers.made[0].cancelled == 1)
    }

    @Test func registration_cancel_closesTheSheet() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)

        sut.cancel()

        #expect(await request.value == .cancelled)
        #expect(controllers.made[0].cancelled == 1)
    }

    @Test func aSignInAfterASignUpSheet_theOldSheetsLateAnswer_isDropped() async {
        let (sut, controllers) = makeSUT()
        let signup = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)
        let signIn = Task { await sut.assertion(for: PasskeyFixtures.challenge) }
        await untilShown(controllers, count: 2)

        #expect(await signup.value == .cancelled)
        sut.receive(.credential(CreatedPasskey()), from: controllers.made[0])
        sut.receive(.credential(Self.picked), from: controllers.made[1])
        #expect(await signIn.value == .assertion(PasskeyFixtures.assertion))
    }

    @Test func aSignInCredential_isNotAPasskeyCreated() async {
        let (sut, controllers) = makeSUT()
        let request = Task { await sut.registration(for: Self.signupChallenge) }
        await untilShown(controllers)

        sut.receive(.credential(Self.picked), from: controllers.made[0])

        #expect(await request.value == .failed)
    }

    @Test func theRegistrationRequest_carriesTheOfferAsSent() {
        let request = PasskeyRegistrationRequestBuilder.request(for: SignupPasskeyChallenge(
            relyingPartyID: "login.example.com", challenge: Data("challenge-1".utf8), userID: Data("user-1".utf8),
            userName: "sarah.doe@example.com", userDisplayName: "Sarah", userVerification: .required))
        #expect(request.relyingPartyIdentifier == "login.example.com")
        #expect(request.challenge == Data("challenge-1".utf8))
        #expect(request.userID == Data("user-1".utf8))
        #expect(request.name == "sarah.doe@example.com")
        #expect(request.displayName == "Sarah")
        #expect(request.userVerificationPreference == .required)
    }

    @Test func cancel_withNothingUp_isHarmless() {
        let (sut, controllers) = makeSUT()
        sut.cancel()
        #expect(controllers.made.isEmpty)
    }
}
