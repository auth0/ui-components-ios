import Auth0
import Foundation

/// The tenant wants more than sign-up gives once the account is created (a second factor to set up, say), and the app
/// has something that runs it. The coordinator hands the context over; sending the confirmation again would get the
/// same answer.
struct SignupAdditionalStepRequired: Error {
    let context: AdditionalStepContext
}

/// Credentials delivered by an additional step that follows sign-up: the account was created at the confirmation, so
/// once the app has taken the credentials it is also told so, as when the confirmation itself returns them.
@MainActor
struct AccountCreatingDelivery: CredentialsDelivering {
    let delivery: CredentialsDelivering

    func deliver(credentials: Credentials) throws {
        try delivery.deliver(credentials: credentials)
        delivery.accountCreated()
    }
}
