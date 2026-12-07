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

    @Test func cancel_withNothingUp_isHarmless() {
        let (sut, controllers) = makeSUT()
        sut.cancel()
        #expect(controllers.made.isEmpty)
    }
}
