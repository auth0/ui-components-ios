@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

@Suite
@MainActor
struct EmbeddedPushBindingTests {

    private let menu: [NextAction] = [
        .verifyOTP(channel: .totp, identifier: nil), .verifyRecoveryCode,
        .challengePhone(index: 0, identifier: "•••9239", deliveryMethods: [.text, .voice]),
        .challengeEmail(index: 0, identifier: "s***@o***"),
        .challengePush(index: 0, name: "iPhone"), .challengePush(index: 3, name: "iPad"),
        .identifyPhone, .unknown(rawAction: "action:x")
    ]

    @Test func theBinding_readsOnlyItsOwnFactorsOffers_fromTheServersMenu() {
        let offers = EmbeddedPushBinding().offers(in: menu)
        #expect(offers.map(\.id) == ["push:0", "push:3"])
        #expect(offers.map(\.label) == ["iPhone", "iPad"])
        #expect(offers.map(\.reference) == [0, 3], "the server's index, not a position in the list")
        #expect(offers.allSatisfy { $0.factor == .push })
    }

    @Test func aMenuWithoutPush_givesNoOffers() {
        #expect(EmbeddedPushBinding().offers(in: [.verifyOTP(channel: .totp, identifier: nil)]).isEmpty)
    }

    @Test func theBinding_advertisesWhatPushNeeds() {
        #expect(EmbeddedPushBinding().capabilities == [.challengePush, .verifyOob])
    }

    @Test func theAdditionalStep_advertisesTheUnionOfItsBindings_withoutRepeats() {
        #expect(EmbeddedMfaStep().capabilities
                == [.challengePush, .verifyOob, .challengePhone, .verifyOTP, .challengeEmail,
                    .verifyRecoveryCode, .confirmRecoveryCode])
        #expect(EmbeddedMfaStep(bindings: []).capabilities.isEmpty)
        #expect(EmbeddedMfaStep(bindings: [EmbeddedPushBinding(), EmbeddedPushBinding()]).capabilities
                == [.challengePush, .verifyOob])
    }

    /// With the login's own steps, this is what `authorize` is asked to route to: Email and SMS OTP, a username with
    /// its password, then Guardian push and the recovery code. The phone, email and authenticator app codes need steps
    /// the login already lists, so they appear once.
    @Test func withTheLoginsOwnSteps_theCapabilitiesAreEmailPhonePasswordPushAndRecovery_eachOnce() {
        #expect(LiveEmbeddedAuthClient.capabilities(adding: EmbeddedMfaStep().capabilities)
                == [.identifyEmail, .challengeEmail, .identifyPhone, .challengePhone, .verifyOTP,
                    .identifyUsername, .verifyPassword, .challengePush, .verifyOob,
                    .verifyRecoveryCode, .confirmRecoveryCode])
    }
}

@Suite
@MainActor
struct EmbeddedMfaStagerTests {

    private let store = StubCredentialsDelivery()
    private var sut: EmbeddedMfaStager { EmbeddedMfaStager(delivery: store) }

    @Test func staging_storesNothing_commitStoresOnce() throws {
        let stager = sut
        try stager.stage(Credentials(accessToken: "push"))
        #expect(store.delivered.isEmpty)
        try stager.commit()
        #expect(store.delivered.map(\.accessToken) == ["push"])
        #expect(throws: MfaError.unexpected(nil)) { try stager.commit() }
        #expect(store.delivered.count == 1)
    }

    @Test func anAppFailure_isCredentialsNotSaved() throws {
        store.error = NSError(domain: "app", code: -25308)
        let stager = sut
        try stager.stage(Credentials())
        #expect(throws: MfaError.credentialsNotSaved) { try stager.commit() }
    }

    @Test func abandon_dropsWhatIsStaged() throws {
        let stager = sut
        try stager.stage(Credentials(accessToken: "push"))
        stager.abandon()
        #expect(throws: MfaError.unexpected(nil)) { try stager.commit() }
        #expect(store.delivered.isEmpty)
    }

    @Test func aSignInAcceptedAfterTheFlowEnded_isNotStaged() {
        let stager = sut
        stager.abandon()
        #expect(throws: MfaError.cancelled) { try stager.stage(Credentials(accessToken: "late")) }
        #expect(throws: MfaError.unexpected(nil)) { try stager.commit() }
        #expect(store.delivered.isEmpty)
    }
}

@Suite
struct EmbeddedMfaErrorsTests {

    @Test(arguments: [
        ("authorization_rejected", MfaError.rejected),
        ("challenge_expired", .tokenExpired),
        ("no_eligible_factors", .noEligibleFactors),
        ("too_many_wrong_otp_attempts", .tooManyAttempts),
        // The server closes the session: no screen can stay up and try again.
        ("too_many_resend_attempts", .unexpected("Too many attempts. Please try again later.")),
        ("too_many_authenticators",
         .unexpected("You've reached the limit of verification methods for this account. "
                     + "Please sign in with one you already have."))
    ])
    func terminalReasons_mapToTheirError(description: String, expected: MfaError) {
        let error = EmbeddedAuthFixtures.terminal("access_denied", description: description)
        #expect(EmbeddedMfaErrors.map(error) == expected)
    }

    @Test func sessionsThatEnded_areTokenInvalid() {
        #expect(EmbeddedMfaErrors.map(EmbeddedAuthFixtures.noActiveSession) == .tokenInvalid)
    }

    @Test func noConnection_isNetwork() {
        #expect(EmbeddedMfaErrors.map(EmbeddedAuthFixtures.network) == .network)
    }

    @Test func anIPBlock_carriesItsOwnWording() {
        let error = EmbeddedAuthFixtures.terminal("too_many_requests", description: "ip_blocked", statusCode: 429)
        #expect(EmbeddedMfaErrors.map(error) == .unexpected("Sign-in is temporarily blocked. Please try again later."))
    }

    @Test func anActionsRefusal_carriesItsOwnWords_whenItHasThem() {
        let error = EmbeddedAuthFixtures.terminal("access_denied", description: "denied",
                                                  customMessage: "Blocked by policy.")
        #expect(EmbeddedMfaErrors.map(error) == .unexpected("Blocked by policy."))
    }

    @Test func aRefusalWithNoWords_carriesNone_soTheScreenUsesItsOwn() {
        let error = EmbeddedAuthFixtures.terminal("access_denied", description: "denied")
        #expect(EmbeddedMfaErrors.map(error) == .unexpected(nil))
    }
}

/// The one predicate every code check reads, so a sub-reason Auth0.swift adds changes one file.
@Suite
struct EmbeddedMfaReasonsTests {

    private func reason(_ subReason: String) -> EmbeddedAuthErrorReason.InsufficientAuthorization? {
        guard case let .insufficientAuthorization(reason, _) = EmbeddedAuthFixtures.needs([], subReason: subReason)
            .reason else { return nil }
        return reason
    }

    @Test(arguments: ["invalid_code", "invalid_identifier_or_code"])
    func aWrongCode_isRecognised(_ subReason: String) {
        #expect(reason(subReason)?.isWrongCode == true)
    }

    /// Everything else that can come with `insufficient_authorization`, including the beta.6 additions.
    @Test(arguments: ["authorization_pending", "slow_down", "invalid_identifier_or_password", "password_required",
                      "password_not_accepted", "invalid_password", "invalid_phone", "too_many_requests",
                      "enrollment_expired", "validation_error", "custom_fields_max_size_exceeded", "password_leaked",
                      "a plain continuation"])
    func anyOtherAnswer_isNotAWrongCode(_ subReason: String) {
        #expect(reason(subReason)?.isWrongCode == false)
    }
}

@Suite
@MainActor
struct EmbeddedPushTransportTests {

    private typealias Fix = EmbeddedAuthFixtures

    private let client = StubEmbeddedAuthClient()
    private let store = StubCredentialsDelivery()
    private let iPhone = MfaFactorOffer(id: "push:0", factor: .push, label: "iPhone", reference: 0)
    private let menuOffer = scriptedOffer("push:9", factor: .push, label: "menu")

    private func make() -> (EmbeddedPushTransport, EmbeddedMfaStager) {
        let stager = EmbeddedMfaStager(delivery: store)
        return (EmbeddedPushTransport(client: client, stager: stager, gate: EmbeddedRequestGate(),
                                      menu: { [menuOffer] _ in [menuOffer] }), stager)
    }

    // MARK: Sending

    @Test func sendPush_usesTheOffersReference_andReportsTheServersInterval() async throws {
        client.challengePushResults = [Fix.needs([Fix.verifyOob(pollInMs: 3_000), Fix.challengePush])]
        let ipad = MfaFactorOffer(id: "push:2", factor: .push, label: "iPad", reference: 2)
        let pending = try await make().0.sendPush(to: ipad)
        #expect(client.calls == [.challengePush(index: 2)])
        #expect(pending == PushPending(retryAfterMs: 3_000, canResend: true))
    }

    @Test func sendPush_withoutAnApprovalStep_isUnexpected() async {
        client.challengePushResults = [Fix.needs([Fix.verifyTOTP])]
        await #expect(throws: MfaError.unexpected(nil)) { try await make().0.sendPush(to: iPhone) }
    }

    @Test func sendPush_whenTheLoopClosesWithoutAnApproval_isUnexpected() async {
        client.challengePushResults = [nil]
        await #expect(throws: MfaError.unexpected(nil)) { try await make().0.sendPush(to: iPhone) }
    }

    @Test func sendPush_offline_isNetwork() async {
        client.challengePushResults = [Fix.network]
        await #expect(throws: MfaError.network) { try await make().0.sendPush(to: iPhone) }
    }

    @Test func sendPush_withoutAReference_isUnexpected() async {
        await #expect(throws: MfaError.unexpected(nil)) {
            try await make().0.sendPush(to: MfaFactorOffer(id: "push:x", factor: .push, label: nil))
        }
        #expect(client.calls.isEmpty)
    }

    // MARK: Checking

    @Test func check_pendingAndSlowDown_carryTheInterval() async throws {
        client.verifyOobResults = [
            .failure(Fix.needs([Fix.verifyOob(pollInMs: 3_000)], subReason: "authorization_pending")),
            .failure(Fix.needs([Fix.verifyOob(pollInMs: 4_000)], subReason: "slow_down"))
        ]
        let transport = make().0
        #expect(try await transport.checkApproval() == .pending(retryAfterMs: 3_000, canResend: false))
        #expect(try await transport.checkApproval() == .slowDown(retryAfterMs: 4_000, canResend: false))
    }

    /// The server stops offering the push at its resend limit; every answer says again whether it can be resent.
    @Test func check_saysWhetherThePushCanStillBeResent() async throws {
        client.verifyOobResults = [
            .failure(Fix.needs([Fix.verifyOob(pollInMs: 3_000), Fix.challengePush],
                               subReason: "authorization_pending")),
            .failure(Fix.needs([Fix.verifyOob(pollInMs: 3_000)], subReason: "authorization_pending"))
        ]
        let transport = make().0
        #expect(try await transport.checkApproval() == .pending(retryAfterMs: 3_000, canResend: true))
        #expect(try await transport.checkApproval() == .pending(retryAfterMs: 3_000, canResend: false))
    }

    @Test func check_approval_onlyStages_theCoreDecidesWhenToStore() async throws {
        client.verifyOobResults = [.success(Credentials(accessToken: "push"))]
        let (transport, stager) = make()
        #expect(try await transport.checkApproval() == .approved)
        #expect(store.delivered.isEmpty)
        try stager.commit()
        #expect(store.delivered.map(\.accessToken) == ["push"])
    }

    @Test func check_approvedAndAnotherFactorIsNeeded_usesTheWholeMenu() async throws {
        client.verifyOobResults = [.failure(Fix.needs([Fix.challengePush]))]
        #expect(try await make().0.checkApproval() == .anotherFactor([menuOffer]))
    }

    @Test(arguments: [
        ("authorization_rejected", MfaError.rejected),
        ("challenge_expired", .tokenExpired)
    ])
    func check_terminalAnswers_throwTheirError(description: String, expected: MfaError) async {
        client.verifyOobResults = [.failure(Fix.terminal("access_denied", description: description))]
        await #expect(throws: expected) { try await make().0.checkApproval() }
    }

    @Test func anApprovalThatArrivesAfterTheFlowEnded_isNotStaged() async {
        client.verifyOobResults = [.success(Credentials(accessToken: "late"))]
        let (transport, stager) = make()
        stager.abandon()
        await #expect(throws: MfaError.cancelled) { try await transport.checkApproval() }
        #expect(store.delivered.isEmpty)
    }
}

/// The adapter is asked for a session every time the login needs a step, so it must keep nothing between them.
@Suite
@MainActor
struct EmbeddedMfaStepTests {

    private typealias Fix = EmbeddedAuthFixtures

    private let clock = RecordingMfaClock()

    private func context(_ client: StubEmbeddedAuthClient, _ store: StubCredentialsDelivery) -> AdditionalStepContext {
        AdditionalStepContext(nextActions: [.challengePush(index: 0, name: "iPhone")], client: client,
                              credentialsDelivery: store)
    }

    private func eventually(_ condition: () -> Bool) async {
        for _ in 0..<10_000 where !condition() { await Task.yield() }
    }

    @Test func oneProvider_runsSeveralIndependentSessions() async {
        let provider = EmbeddedMfaStep(clock: clock)
        let first = StubEmbeddedAuthClient()
        let firstStore = StubCredentialsDelivery()
        first.challengePushResults = [Fix.needs([Fix.verifyOob()])]
        clock.suspends = true
        let firstDelegate = RecordingAdditionalStepDelegate()
        let firstSession = provider.makeSession(context: context(first, firstStore), delegate: firstDelegate)
        firstSession.start()
        await eventually { first.calls.contains(.challengePush(index: 0)) }
        firstSession.cancel()
        await firstSession.cancelAndWait()
        #expect(firstDelegate.results == [.cancelled])

        // A second run on the same provider, over a different sign-in, is not affected by the first.
        clock.suspends = false
        let second = StubEmbeddedAuthClient()
        let secondStore = StubCredentialsDelivery()
        second.challengePushResults = [Fix.needs([Fix.verifyOob()])]
        second.verifyOobResults = [.success(Credentials(accessToken: "second"))]
        let secondDelegate = RecordingAdditionalStepDelegate()
        let secondSession = provider.makeSession(context: context(second, secondStore), delegate: secondDelegate)
        secondSession.start()
        await eventually { !secondDelegate.results.isEmpty }

        #expect(secondDelegate.results == [.completed])
        #expect(secondStore.delivered.map(\.accessToken) == ["second"])
        #expect(firstStore.delivered.isEmpty, "the first sign-in was cancelled and stays undelivered")
        #expect(firstSession !== secondSession)
    }

    @Test func severalSessionsMayBeAliveTogether_withoutSharingCredentials() async {
        let provider = EmbeddedMfaStep(clock: clock)
        var stores: [StubCredentialsDelivery] = []
        var delegates: [RecordingAdditionalStepDelegate] = []
        var sessions: [AdditionalStepSession] = []
        for token in ["one", "two"] {
            let client = StubEmbeddedAuthClient()
            let store = StubCredentialsDelivery()
            client.challengePushResults = [Fix.needs([Fix.verifyOob()])]
            client.verifyOobResults = [.success(Credentials(accessToken: token))]
            let delegate = RecordingAdditionalStepDelegate()
            sessions.append(provider.makeSession(context: context(client, store), delegate: delegate))
            stores.append(store)
            delegates.append(delegate)
        }
        sessions.forEach { $0.start() }
        await eventually { delegates.allSatisfy { !$0.results.isEmpty } }
        #expect(stores.map { $0.delivered.map(\.accessToken) } == [["one"], ["two"]])
    }

    /// The modifier takes a closure that answers; a closure that only logs must say so (`.notHandled`).
    @Test func onMfaError_takesAClosureThatAnswers() {
        let view = EmbeddedLoginView(connection: "email") { _ in }.onMfaError { error in
            if case .noEligibleFactors = error { return .handled }
            return .notHandled
        }
        _ = view
        #expect(MfaErrorHandling.handled != MfaErrorHandling.notHandled)
    }

    @Test func theAppsErrorHandler_isSharedByEveryRun() async {
        let provider = EmbeddedMfaStep(clock: clock)
        var reported: [MfaError] = []
        provider.errorHandler = { reported.append($0); return .notHandled }
        for _ in 0..<2 {
            let client = StubEmbeddedAuthClient()
            client.challengePushResults = [Fix.network]
            let delegate = RecordingAdditionalStepDelegate()
            let session = provider.makeSession(context: context(client, StubCredentialsDelivery()), delegate: delegate)
            session.start()
            await eventually { !delegate.results.isEmpty }
        }
        #expect(reported == [.network, .network])
    }
}
