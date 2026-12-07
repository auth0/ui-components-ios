@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// What the first screen draws of a passkey: where its errors go, what spins, what waits, the order under "OR", and
/// what `EmbeddedLoginView(passkey:)` builds.
@Suite
@MainActor
struct LoginPasskeyScreenTests {

    private func context(submitting: Bool = false, error: AuthFailure? = nil,
                         passkey: PasskeySignIn = PasskeySignIn(isAvailable: true)) -> RenderContext {
        RenderContext(identifier: nil, signUp: nil, isSubmitting: submitting, inputError: error, passkey: passkey,
                      dispatch: { _ in }, resend: {}, back: {})
    }

    private func firstScreen(_ ctx: RenderContext) -> FirstScreenState {
        LoginRenderer.firstScreen(.email, context: ctx)
    }

    // MARK: Where an error goes

    @Test func aPasskeyFailure_goesUnderTheButton() {
        let state = firstScreen(context(error: .passkeyFailed))
        #expect(state.fieldError == nil)
        #expect(state.passkey?.errorMessage == AuthFailure.passkeyFailed.message(for: .email))
    }

    @Test func aPasskeyFailure_goesUnderTheField_onceTheButtonHasGone() {
        let state = firstScreen(context(error: .passkeyUnavailable, passkey: PasskeySignIn(isAvailable: false)))
        #expect(state.passkey == nil)
        #expect(state.fieldError == AuthFailure.passkeyUnavailable.message(for: .email))
    }

    @Test func anyOtherError_goesUnderTheField() {
        let state = firstScreen(context(error: .codeNotSent))
        #expect(state.fieldError == AuthFailure.codeNotSent.message(for: .email))
        #expect(state.passkey?.errorMessage == nil)
    }

    // MARK: What spins and what waits

    @Test func whileThePasskeyRuns_onlyItsButtonSpins_andTheFormWaits() {
        let running = PasskeySignIn(isAvailable: true, isInProgress: true)
        let state = firstScreen(context(submitting: true, passkey: running))
        #expect(!state.isLoading, "Continue doesn't spin for the passkey's request")
        #expect(state.passkey?.isLoading == true)
        #expect(LoginIdentifierScreen.formIgnoresInput(passkey: state.passkey), "but the field and Continue wait")
    }

    @Test func whileContinueRuns_itSpins_andThePasskeyDoesnt() {
        let state = firstScreen(context(submitting: true))
        #expect(state.isLoading)
        #expect(state.passkey?.isLoading == false)
        #expect(!LoginIdentifierScreen.formIgnoresInput(passkey: state.passkey))
    }

    @Test func noPasskey_neverLocksTheForm() {
        #expect(!LoginIdentifierScreen.formIgnoresInput(passkey: nil))
    }

    // MARK: The order under "OR"

    @Test func thePasskey_comesFirst_thenTheOtherWaysInTheTenantsOrder() {
        typealias Way = LoginIdentifierScreen.OtherWay
        #expect(LoginIdentifierScreen.otherWays([.phone, .password], passkey: true)
                == [Way.passkey, .channel(.phone), .channel(.password)])
        #expect(LoginIdentifierScreen.otherWays([.password, .email], passkey: true)
                == [Way.passkey, .channel(.password), .channel(.email)], "the others keep the tenant's order")
        #expect(LoginIdentifierScreen.otherWays([.phone], passkey: false) == [Way.channel(.phone)])
    }

    @Test func aPasskeyAlone_isStillAWayUnderOR() {
        #expect(LoginIdentifierScreen.otherWays([], passkey: true) == [.passkey])
        #expect(LoginIdentifierScreen.otherWays([], passkey: false).isEmpty)
    }

    @Test func theScreen_handsTheBrandsLayoutAnORPiece_forAPasskeyAlone() {
        final class Seen { var parts: [EmbeddedEntryParts] = [] }
        let withPasskey = Seen(), without = Seen()
        func layout(_ seen: Seen) -> EmbeddedEntryLayout {
            EmbeddedEntryLayout { parts in
                seen.parts.append(parts)
                return Text("custom layout")
            }
        }
        func draw(_ view: some View) { _ = ImageRenderer(content: view.frame(width: 390, height: 800)).cgImage }

        draw(LoginIdentifierScreen(channel: .email, alternatives: [], passkey: LoginPasskeyOption(),
                                   onContinue: { _ in })
            .embeddedEntryLayout(layout(withPasskey)))
        draw(LoginIdentifierScreen(channel: .email, alternatives: [], onContinue: { _ in })
            .embeddedEntryLayout(layout(without)))

        #expect(withPasskey.parts.last?.alternatives != nil, "the passkey is another way, so custom layouts get it")
        #expect(without.parts.last?.alternatives == nil)
    }

    // MARK: EmbeddedLoginView(passkey:)

    @Test func passkeys_areOffOnlyUntilTheAppTurnsThemOn() {
        // The default, read from the initialiser: an app that upgrades shows no passkey until it has done the setup.
        let parameter = Mirror(reflecting: EmbeddedLoginView { _ in }).children.first { $0.label == "passkey" }
        #expect(parameter?.value as? EmbeddedLoginPasskey == .hidden)
    }

    @Test func offered_advertisesPasskeys_andBuildsTheSheet() {
        #expect(EmbeddedLoginPasskey.offered.isAdvertised)
        #expect(EmbeddedLoginPasskey.offered.makeAuthorizer() is SystemPasskeyAuthorizer)
    }

    @Test func hidden_advertisesNothing_andBuildsNoSheet() {
        #expect(!EmbeddedLoginPasskey.hidden.isAdvertised)
        #expect(EmbeddedLoginPasskey.hidden.makeAuthorizer() == nil)
    }

    @Test func aLoginWithoutASheet_neverShowsTheButton() async {
        let interactor = ScriptedAuthInteractor(discover: .success([.emailOTP(connection: "db"),
                                                                    .passkey(connection: "db")]))
        let sut = LoginFlowCoordinator(interactor: interactor,
                                       passkeyAuthorizer: EmbeddedLoginPasskey.hidden.makeAuthorizer())
        await sut.send(.start)
        #expect(!sut.passkey.isAvailable)
    }
}
