@testable import Auth0UniversalComponents
import Auth0
import Foundation
import Testing

/// What an Auth0 Action says when it refuses a sign-up is shown as the Action wrote it, and our own sentence stands in
/// when it set none. The text is the app's own tenant's, so it is shown and never logged.
@Suite
struct SignupServerMessageTests {
    private typealias Fixtures = EmbeddedAuthFixtures

    @Test func aDeny_showsTheActionsMessage() {
        let error = Fixtures.terminal("access_denied", description: "denied", customMessage: "Sign-ups are closed.")

        let failure = SignupFailure(error)

        #expect(failure == .denied(serverText: "Sign-ups are closed."))
        #expect(failure?.message(for: .email) == "Sign-ups are closed.")
        #expect(failure?.endsSignup == true)
    }

    @Test func aDeny_withoutAMessage_saysOurSentence() {
        let failure = SignupFailure(Fixtures.terminal("access_denied", description: "denied"))

        #expect(failure?.message(for: .email) == "We couldn't create your account. Please try again later.")
    }

    @Test func aValidationError_showsTheActionsMessage_andStaysOpen() {
        let error = Fixtures.needs([Fixtures.identifyEmail], subReason: "validation_error",
                                   customMessage: "Use your work email.")

        let failure = SignupFailure(error)

        #expect(failure == .rejectedByAction(serverText: "Use your work email."))
        #expect(failure?.message(for: .email) == "Use your work email.")
        #expect(failure?.endsSignup == false)
    }

    @Test func aValidationError_withoutAMessage_saysOurSentence() {
        let failure = SignupFailure(Fixtures.needs([Fixtures.identifyEmail], subReason: "validation_error"))

        #expect(failure?.message(for: .email)
                == "We couldn't create your account with these details. Please check them and try again.")
    }

    /// Only a deny and a validation error carry an Action's message; a message that comes with anything else is not shown.
    @Test func aMessageOnAnotherAnswer_isNotShown() {
        let error = Fixtures.terminal("access_denied", description: "too_many_wrong_otp_attempts",
                                      customMessage: "Something else.")

        #expect(SignupFailure(error)?.message(for: .email) == "Too many incorrect codes. Please start again.")
    }

    @Test func theSignInsAccessDenied_showsTheActionsMessage() {
        let withText = Fixtures.terminal("access_denied", description: "denied", customMessage: "Blocked by policy.")
        let withoutText = Fixtures.terminal("access_denied", description: "denied")

        #expect(withText.displayMessage == "Blocked by policy.")
        #expect(withoutText.displayMessage == nil)
    }
}
