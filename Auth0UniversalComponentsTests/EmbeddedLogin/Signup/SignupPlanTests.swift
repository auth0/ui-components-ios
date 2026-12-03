import Auth0
import Testing
@testable import Auth0UniversalComponents

/// The server's lists for a sign-up with two identifiers, replayed one by one. Like the coordinator, each step keeps
/// what is `held` (typed, not sent yet) and what is `verified`, and asks the plan what to do after the answer.
@Suite struct SignupPlanTests {

    private let email = SignupIdentifierValue(kind: .email, value: "sarah.doe@example.com")
    private let phone = SignupIdentifierValue(kind: .phone, value: "+15551234567")

    private let challengeEmail = NextAction.challengeEmail(index: 1, identifier: "s***@atko.email")
    private let verifyEmail = NextAction.verifyOTP(channel: .email, identifier: nil)
    private let challengePhone = NextAction.challengePhone(index: 1, identifier: "(4**)***-*900",
                                                          deliveryMethods: [.text, .voice])
    private let verifySMS = NextAction.verifyOTP(channel: .sms, identifier: "+1***99")

    private func offer(email: Bool, phone: Bool) -> NextAction {
        .signup(identifiers: [SignupIdentifier(type: .email, isRequired: email),
                              SignupIdentifier(type: .phone, isRequired: phone)],
                passwordRequirement: CredentialRequirement.none)
    }

    private func menu(_ actions: [NextAction], roles: SignupRoles) -> SignupMenu {
        SignupMenu(actions, preferring: roles.required)
    }

    // MARK: A verified identifier is never asked for again

    @Test func aMenuThatStillListsAVerifiedIdentifier_isNotAskedForItAgain() throws {
        let roles = SignupRoles(required: [.email, .phone])
        let stale = menu([.identifyEmail], roles: roles)    // the server keeps offering the email to be typed
        #expect(SignupPlan.next(menu: stale, held: []) == .ask(.email))
        #expect(SignupPlan.next(menu: stale, held: [], verified: [.email]) == .stuck)
        let both = menu([.identifyEmail, .identifyPhone], roles: roles)
        #expect(SignupPlan.next(menu: both, held: [], verified: [.email]) == .ask(.phone))
    }

    // MARK: Both required

    @Test func bothRequired_replaysTheServersListsStepByStep() throws {
        let initial = [offer(email: true, phone: true), .identifyEmail, .identifyPhone]
        let roles = try #require(SignupOffer(in: initial)).roles
        #expect(roles == SignupRoles(required: [.email, .phone]))

        // open: Continue sends the first value, the other is held
        var held = SignupForm.queue([phone, email], roles: roles)
        #expect(held == [email, phone])
        #expect(SignupPlan.next(menu: menu([.identifyEmail, .identifyPhone], roles: roles), held: []) == .ask(.email))
        held.removeFirst()

        // 2: identify email, challenge email. The code screen is up, and the phone is still held.
        let afterIdentify = menu([verifyEmail, challengeEmail, .identifyEmail, .identifyPhone], roles: roles)
        #expect(afterIdentify.challenge == SignupChallenge(index: 1))

        // 3: the email's code is verified; only the phone is offered, no confirm
        let afterEmail = menu([.identifyPhone], roles: roles)
        #expect(!afterEmail.canConfirm)
        #expect(SignupPlan.next(menu: afterEmail, held: held) == .identify(phone))
        held.removeAll { $0 == phone }

        // 4: identify phone: a code to send, by text or voice
        let afterPhone = menu([challengePhone, .identifyPhone], roles: roles)
        #expect(afterPhone.challenge?.deliveries == [.text, .voice])

        // 5: the phone's code is sent by text: the code screen is up, and the menu still lists the identify action.
        // Nothing is held, so the plan would only ask again: it is not run here (see the hazard test below).
        let afterSend = menu([verifySMS, challengePhone, .identifyPhone], roles: roles)
        #expect(afterSend.challenge != nil)
        #expect(!afterSend.canConfirm)
        #expect(SignupPlan.next(menu: afterSend, held: held) == .ask(.phone))

        // the phone's code is verified; only confirm is left
        let afterCode = menu([.confirmSignup(password: nil)], roles: roles)
        #expect(SignupPlan.next(menu: afterCode, held: held) == .confirm)
    }

    @Test func bothRequired_withoutTheValuesHeld_asksForWhatTheMenuOffers() {
        let roles = SignupRoles(required: [.email, .phone])
        #expect(SignupPlan.next(menu: menu([.identifyPhone], roles: roles), held: []) == .ask(.phone))
    }

    // MARK: One required, one optional

    @Test func emailRequired_phoneOptionalAndLeftEmpty_confirmsRightAfterTheEmail() throws {
        let initial = [offer(email: true, phone: false), .identifyEmail, .identifyPhone]
        let roles = try #require(SignupOffer(in: initial)).roles
        #expect(roles == SignupRoles(required: [.email], optional: [.phone]))

        var held = SignupForm.queue([email, SignupIdentifierValue(kind: .phone, value: "")], roles: roles)
        #expect(held == [email])
        #expect(SignupPlan.next(menu: menu([.identifyEmail, .identifyPhone], roles: roles), held: []) == .ask(.email))
        held.removeFirst()

        // after the email's code the phone is still offered, with confirm
        let afterEmail = menu([.identifyPhone, .confirmSignup(password: nil)], roles: roles)
        #expect(afterEmail.canConfirm)
        #expect(SignupPlan.next(menu: afterEmail, held: held) == .confirm)
    }

    @Test func emailRequired_phoneOptionalAndHeld_sendsThePhone_thenConfirmsAfterItsCode() throws {
        let initial = [offer(email: true, phone: false), .identifyEmail, .identifyPhone]
        let roles = try #require(SignupOffer(in: initial)).roles

        var held = SignupForm.queue([phone, email], roles: roles)
        #expect(held == [email, phone])
        held.removeFirst()

        // the email is verified: confirm is on offer, but the phone is held, so it is sent
        let afterEmail = menu([.identifyPhone, .confirmSignup(password: nil)], roles: roles)
        #expect(SignupPlan.next(menu: afterEmail, held: held) == .identify(phone))
        held.removeAll { $0 == phone }

        // the phone is identified: a code on its way, still editable, and the menu still offers to confirm
        let afterPhone = menu([challengePhone, .identifyPhone, .confirmSignup(password: nil)], roles: roles)
        #expect(afterPhone.challenge != nil)
        #expect(afterPhone.canConfirm)

        // verified: confirm only, nothing held
        let afterCode = menu([.confirmSignup(password: nil)], roles: roles)
        #expect(SignupPlan.next(menu: afterCode, held: held) == .confirm)
    }

    @Test func emailOptional_phoneRequired_startsOnThePhone() throws {
        let initial = [offer(email: false, phone: true), .identifyEmail, .identifyPhone]
        let roles = try #require(SignupOffer(in: initial)).roles
        let queue = SignupForm.queue([email, phone], roles: roles)
        #expect(queue == [phone, email])
        // the server lists the email first; the sign-up still asks for what it requires
        #expect(SignupPlan.next(menu: menu([.identifyEmail, .identifyPhone], roles: roles), held: []) == .ask(.phone))

        // the phone is verified: the optional email is still offered, with confirm
        let afterPhone = menu([.identifyEmail, .confirmSignup(password: nil)], roles: roles)
        #expect(afterPhone.canConfirm)
        // the email is held, so it is sent
        #expect(SignupPlan.next(menu: afterPhone, held: [email]) == .identify(email))
        // nothing is held, so the account is created
        #expect(SignupPlan.next(menu: afterPhone, held: []) == .confirm)
    }

    // MARK: The rules on their own

    @Test func theFirstHeldValueTheMenuAsksFor_isSent() {
        let menu = SignupMenu([.identifyPhone])
        #expect(SignupPlan.next(menu: menu, held: [email, phone]) == .identify(phone))
    }

    @Test func aHeldValue_blocksConfirm() {
        let menu = SignupMenu([.identifyPhone, .confirmSignup(password: nil)])
        #expect(SignupPlan.next(menu: menu, held: [phone]) == .identify(phone))
    }

    @Test func nothingToDo_isStuck() {
        #expect(SignupPlan.next(menu: SignupMenu([]), held: []) == .stuck)
        #expect(SignupPlan.next(menu: SignupMenu([]), held: [phone]) == .stuck)
    }

    @Test func confirmOnOffer_withAnOptionalValueTheMenuDoesNotAskFor_confirms() {
        // email is verified and required; the held phone is optional and the menu has no use for it
        #expect(SignupPlan.next(menu: SignupMenu([.confirmSignup(password: nil)]), held: [phone]) == .confirm)
        #expect(SignupPlan.next(menu: SignupMenu([.confirmSignup(password: nil), .identifyEmail]), held: [phone])
                == .confirm)
    }

    @Test func confirmOnOffer_withAHeldValueTheMenuAsksFor_stillSendsIt() {
        #expect(SignupPlan.next(menu: SignupMenu([.confirmSignup(password: nil), .identifyPhone]), held: [phone])
                == .identify(phone))
    }

    @Test func rightAfterAnIdentify_thePlanWouldSendTheHeldValueTooEarly() {
        // A documented hazard, not a behaviour to rely on: both required, the email was just identified, so the menu
        // is the code on its way next to the identify actions. Callers run the plan only after `open` and a verified
        // code, never here.
        let roles = SignupRoles(required: [.email, .phone])
        let menu = menu([verifyEmail, challengeEmail, .identifyEmail, .identifyPhone], roles: roles)
        #expect(SignupPlan.next(menu: menu, held: [phone]) == .identify(phone))
    }

    @Test func aSingleIdentifierSignup_behavesAsBefore() {
        #expect(SignupPlan.next(menu: SignupMenu([.identifyEmail]), held: []) == .ask(.email))
        #expect(SignupPlan.next(menu: SignupMenu([.confirmSignup(password: nil)]), held: []) == .confirm)
    }
}
