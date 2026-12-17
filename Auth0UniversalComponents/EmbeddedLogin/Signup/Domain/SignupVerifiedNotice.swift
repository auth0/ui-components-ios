import Foundation

/// A code was accepted and the sign-up goes on to another screen, which says so ("Email verified"). Each one is new, so
/// a second one is shown even for the same kind.
///
/// When to say it is decided here, and only here, from where the accepted code leads:
///
/// | The code leads to | Said |
/// |---|---|
/// | the other identifier's entry, delivery choice or code | "<kind> verified" |
/// | the password | "<kind> verified" |
/// | the account, created at once | nothing: "Account created" comes first (the app's, through `onAccountCreated`) |
/// | the same identifier's screen again, the form back to fix a value, a failure | nothing |
///
/// It holds for every identifier, first or second.
struct SignupVerifiedNotice: Equatable {
    let id = UUID()
    let kind: SignupIdentifierKind

    /// What the screen that `kind`'s accepted code led to says, if anything.
    static func after(verifying kind: SignupIdentifierKind, leadingTo next: SignupStep) -> SignupVerifiedNotice? {
        // Every step is named, so a new one can't be added without deciding what it says.
        switch next {
        case let .collectIdentifier(other): return other == kind ? nil : SignupVerifiedNotice(kind: kind)
        case let .chooseDelivery(choice): return choice.identifier.kind == kind ? nil : SignupVerifiedNotice(kind: kind)
        case let .collectCode(code): return code.identifier.kind == kind ? nil : SignupVerifiedNotice(kind: kind)
        case .collectPassword, .createPasskey: return SignupVerifiedNotice(kind: kind)
        case .loading, .collectForm, .additionalStep, .authenticated, .unavailable, .failed: return nil
        }
    }
}
