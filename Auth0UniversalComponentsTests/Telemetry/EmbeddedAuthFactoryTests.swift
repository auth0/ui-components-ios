import Auth0
import Foundation
import Testing
@testable import Auth0UniversalComponents

/// The Embedded Login and sign-up clients say who they are, like the My Account client does.
@Suite(.serialized, .mockNetwork)
struct EmbeddedAuthFactoryTests {

    private let domain = "test-tenant.auth0.com"

    private func mockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    /// The `Auth0-Client` header of one request sent through the factory's client, decoded.
    private func sentHeader() async -> [String: Any]? {
        var captured: URLRequest?
        MockURLProtocol.requestHandler = { request in
            captured = request
            let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
            return (response, Data("{}".utf8))
        }
        let auth = EmbeddedAuthFactory.create(clientId: "test_client", domain: domain, session: mockSession())

        // The answer is an error: only the request is looked at.
        _ = try? await auth.authorize(connection: "email").start()

        guard let value = captured?.value(forHTTPHeaderField: "Auth0-Client"),
              let data = Data(base64URLEncoded: value) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    @Test func theClientSendsTheAuth0ClientHeader() async {
        #expect(await sentHeader() != nil)
    }

    @Test func theHeaderNamesThisLibrary() async {
        #expect(await sentHeader()?["name"] as? String == libraryName)
    }

    @Test func theHeaderCarriesThisLibrarysVersion() async {
        #expect(await sentHeader()?["version"] as? String == version)
    }

    @Test func theHeaderStillCarriesAuth0SwiftsVersion() async {
        let env = await sentHeader()?["env"] as? [String: String]
        #expect(env?["core"]?.isEmpty == false)
    }
}

private extension Data {
    init?(base64URLEncoded string: String) {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 { base64 += String(repeating: "=", count: 4 - remainder) }
        self.init(base64Encoded: base64)
    }
}
