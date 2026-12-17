import Auth0
import Foundation
@testable import Auth0UniversalComponents

/// A stand-in for the Embedded Auth server, over `MockURLProtocol`, so a test can run the real Auth0.swift client (and
/// this SDK's own client on top of it) and read what was sent. It records every request body; the test says what each
/// one is answered with.
final class EmbeddedWireServer: @unchecked Sendable {
    typealias Answer = (status: Int, body: [String: Any])

    private let lock = NSLock()
    private var recorded: [[String: Any]] = []
    private var flags: Set<String> = []

    /// Every request body so far, in order.
    var requests: [[String: Any]] { lock.withLock { recorded } }

    /// The bodies sent for one `action:` step.
    func sent(_ action: String) -> [[String: Any]] { requests.filter { $0["action"] as? String == action } }

    /// A switch the test flips and the answers read, guarded by the same lock as the requests, because the answers run
    /// on the URL protocol's thread.
    func set(_ flag: String, _ isOn: Bool = true) {
        lock.withLock { if isOn { flags.insert(flag) } else { flags.remove(flag) } }
    }

    func isSet(_ flag: String) -> Bool { lock.withLock { flags.contains(flag) } }

    /// `insufficient_authorization`: the flow goes on and offers `next`, optionally with a sub-reason.
    static func needs(_ next: [[String: Any]], session: String, subReason: String? = nil) -> Answer {
        var body: [String: Any] = ["error": "insufficient_authorization", "auth_session": session, "next": next]
        if let subReason { body["error_description"] = subReason }
        return (403, body)
    }

    static func denied(_ code: String, _ description: String) -> Answer {
        (403, ["error": code, "error_description": description])
    }

    /// Credentials, as the token endpoint answers them.
    static let credentials: Answer = (200, ["access_token": "at-1", "token_type": "Bearer", "expires_in": 3600])

    /// The real Auth0.swift client over this server. `answer` gets each step's body and says what comes back; the
    /// token endpoint answers with credentials on its own.
    @MainActor
    func auth(answering answer: @escaping @Sendable (_ body: [String: Any]) -> Answer) -> EmbeddedAuth {
        MockURLProtocol.requestHandler = { [self] request in
            let body = request.bodyFields
            lock.withLock { recorded.append(body) }
            let reply = request.url?.path.hasSuffix("oauth/token") == true ? Self.credentials : answer(body)
            let data = try JSONSerialization.data(withJSONObject: reply.body)
            let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil,
                                           headerFields: ["Content-Type": "application/json"])!
            return (response, data)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return Auth0.embeddedAuth(clientId: "CLIENT", domain: "auth.example.com",
                                  session: URLSession(configuration: config))
    }
}
