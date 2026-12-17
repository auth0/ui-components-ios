import Auth0
import Foundation

/// Factory for creating Embedded Login and sign-up clients with telemetry pre-applied.
///
/// The Embedded Login and sign-up interactors use this factory instead of calling `Auth0.embeddedAuth()` directly,
/// like the My Account use cases use ``MyAccountClientFactory``. This ensures the `Auth0-Client` header identifies
/// requests as originating from the UI Components SDK.
struct EmbeddedAuthFactory {
    /// A client for the `clientId` and `domain` in `Auth0.plist`.
    static func create(session: URLSession = .shared, bundle: Bundle = .main) -> EmbeddedAuth {
        var auth = Auth0.embeddedAuth(session: session, bundle: bundle)
        auth.using(inLibrary: libraryName, version: version)
        return auth
    }

    /// A client for the given `clientId` and `domain`, so a test needs no `Auth0.plist`.
    static func create(clientId: String, domain: String, session: URLSession = .shared) -> EmbeddedAuth {
        var auth = Auth0.embeddedAuth(clientId: clientId, domain: domain, session: session)
        auth.using(inLibrary: libraryName, version: version)
        return auth
    }
}
