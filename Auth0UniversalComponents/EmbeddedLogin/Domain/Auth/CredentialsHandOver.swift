import Auth0
import Combine

/// Hands a finished sign-in's credentials to the app that embeds the login. The SDK stores nothing: where the
/// credentials go is the app's decision, and if its handler throws, the sign-in ends as "couldn't be saved".
@MainActor
final class CredentialsHandOver: ObservableObject, CredentialsDelivering {
    typealias Handler = @MainActor (Credentials) throws -> Void

    /// The app's closure. Replaced on every render, so a hand-over always reaches the latest one.
    var handler: Handler
    /// The app's `onAccountCreated`, if it set one. Replaced on every render, like `handler`.
    var onAccountCreated: (@MainActor () -> Void)?

    /// With `deliversOnce`, the app's closure is called for one sign-in only: a second delivery (a request that
    /// outlived its screen, say) is refused as "couldn't be saved". The app's own refusal doesn't count, so the user
    /// can try again.
    private let deliversOnce: Bool
    private var hasDelivered = false

    init(_ handler: @escaping Handler, deliversOnce: Bool = false) {
        self.handler = handler
        self.deliversOnce = deliversOnce
    }

    func deliver(credentials: Credentials) throws {
        if deliversOnce && hasDelivered { throw CredentialsNotSavedError() }
        try handler(credentials)
        hasDelivered = true
    }

    func accountCreated() {
        onAccountCreated?()
    }
}

extension CredentialsHandOver {
    /// A hand-over for one sign-up opened from the login: it delivers once only, and goes through this one, so the
    /// app's latest closures (`handler` and `onAccountCreated`, replaced on every render) are the ones called.
    func forSignup() -> CredentialsHandOver {
        let signup = CredentialsHandOver({ [self] in try self.deliver(credentials: $0) }, deliversOnce: true)
        signup.onAccountCreated = { [self] in self.accountCreated() }
        return signup
    }
}
