@testable import Auth0UniversalComponents
import Auth0
import Foundation

/// Scripted `EmbeddedAuthClient`: each call pops the next result queued for it and records itself.
/// An unscripted call succeeds (`verifyOtp` returns empty credentials).
@MainActor
final class StubEmbeddedAuthClient: EmbeddedAuthClient {

    enum Call: Equatable {
        case authorize(connection: String)
        case identify(_ identifier: String, type: IdentifierType)
        case challengeEmail(index: Int)
        case challengePhone(index: Int, deliveryMethod: PhoneDeliveryMethod)
        case verifyOtp(code: String, type: OtpType)
        case verifyPassword(String)
        case challengePush(index: Int)
        case verifyOob
        case verifyRecoveryCode(code: String)
        case confirmRecoveryCode
        case enrollPhone(_ phone: String, deliveryMethod: PhoneDeliveryMethod)
        case enrollRecoveryCode
        case enrollTotp
        case confirmTotp(code: String)
        case signup
        case confirmSignup
        case verifyPasskey
        case confirmSignupWithPasskey
    }

    private(set) var calls: [Call] = []

    var authorizeResults: [Error?] = []
    var identifyResults: [Error?] = []
    var challengeEmailResults: [Error?] = []
    var challengePhoneResults: [Error?] = []
    var verifyOtpResults: [Result<Credentials, Error>] = []
    var verifyPasswordResults: [Result<Credentials, Error>] = []
    var challengePushResults: [Error?] = []
    var verifyOobResults: [Result<Credentials, Error>] = []
    var verifyRecoveryCodeResults: [Error?] = []
    var confirmRecoveryCodeResults: [Result<Credentials, Error>] = []
    var enrollPhoneResults: [Error?] = []
    var enrollRecoveryCodeResults: [Error?] = []
    var enrollTotpResults: [Error?] = []
    var confirmTotpResults: [Result<Credentials, Error>] = []
    var signupResults: [Error?] = []
    var confirmSignupResults: [Result<Credentials, Error>] = []
    var verifyPasskeyResults: [Result<Credentials, Error>] = []
    var confirmSignupPasskeyResults: [Result<Credentials, Error>] = []
    /// What each `confirmSignup(passkey:)` sent, in order.
    private(set) var confirmedPasskeys: [PasskeyRegistration] = []
    /// What each `confirmSignup(password:)` sent, in order; `nil` for none.
    private(set) var confirmedPasswords: [String?] = []

    func authorize(connection: String) async throws {
        calls.append(.authorize(connection: connection))
        if let error = authorizeResults.popFirst() ?? nil { throw error }
    }

    func identify(_ identifier: String, type: IdentifierType) async throws {
        calls.append(.identify(identifier, type: type))
        if let error = identifyResults.popFirst() ?? nil { throw error }
    }

    func challengeEmail(index: Int) async throws {
        calls.append(.challengeEmail(index: index))
        if let error = challengeEmailResults.popFirst() ?? nil { throw error }
    }

    func challengePhone(index: Int, deliveryMethod: PhoneDeliveryMethod) async throws {
        calls.append(.challengePhone(index: index, deliveryMethod: deliveryMethod))
        if let error = challengePhoneResults.popFirst() ?? nil { throw error }
    }

    func verifyOtp(_ code: String, type: OtpType) async throws -> Credentials {
        calls.append(.verifyOtp(code: code, type: type))
        return try (verifyOtpResults.popFirst() ?? .success(Credentials())).get()
    }

    func verifyPassword(_ password: String) async throws -> Credentials {
        calls.append(.verifyPassword(password))
        return try (verifyPasswordResults.popFirst() ?? .success(Credentials())).get()
    }

    func challengePush(index: Int) async throws {
        calls.append(.challengePush(index: index))
        if let error = challengePushResults.popFirst() ?? nil { throw error }
    }

    func verifyOob() async throws -> Credentials {
        calls.append(.verifyOob)
        return try (verifyOobResults.popFirst() ?? .success(Credentials())).get()
    }

    func verifyRecoveryCode(_ code: String) async throws {
        calls.append(.verifyRecoveryCode(code: code))
        if let error = verifyRecoveryCodeResults.popFirst() ?? nil { throw error }
    }

    func confirmRecoveryCode() async throws -> Credentials {
        calls.append(.confirmRecoveryCode)
        return try (confirmRecoveryCodeResults.popFirst() ?? .success(Credentials())).get()
    }

    func enrollPhone(_ phone: String, deliveryMethod: PhoneDeliveryMethod) async throws {
        calls.append(.enrollPhone(phone, deliveryMethod: deliveryMethod))
        if let error = enrollPhoneResults.popFirst() ?? nil { throw error }
    }

    func enrollRecoveryCode() async throws {
        calls.append(.enrollRecoveryCode)
        if let error = enrollRecoveryCodeResults.popFirst() ?? nil { throw error }
    }

    func enrollTotp() async throws {
        calls.append(.enrollTotp)
        if let error = enrollTotpResults.popFirst() ?? nil { throw error }
    }

    func confirmTotp(_ code: String) async throws -> Credentials {
        calls.append(.confirmTotp(code: code))
        return try (confirmTotpResults.popFirst() ?? .success(Credentials())).get()
    }

    func signup() async throws {
        calls.append(.signup)
        if let error = signupResults.popFirst() ?? nil { throw error }
    }

    func confirmSignup(password: String?) async throws -> Credentials {
        calls.append(.confirmSignup)
        confirmedPasswords.append(password)
        return try (confirmSignupResults.popFirst() ?? .success(Credentials())).get()
    }

    func verifyPasskey(_ assertion: PasskeyAssertion) async throws -> Credentials {
        calls.append(.verifyPasskey)
        return try (verifyPasskeyResults.popFirst() ?? .success(Credentials())).get()
    }

    func confirmSignup(passkey: PasskeyRegistration) async throws -> Credentials {
        calls.append(.confirmSignupWithPasskey)
        confirmedPasskeys.append(passkey)
        return try (confirmSignupPasskeyResults.popFirst() ?? .success(Credentials())).get()
    }
}

final class StubCredentialsDelivery: CredentialsDelivering {
    var error: Error?
    private(set) var delivered: [Credentials] = []
    /// How many times the app was told an account was created.
    private(set) var accountsCreated = 0

    func deliver(credentials: Credentials) throws {
        if let error { throw error }
        delivered.append(credentials)
    }

    func accountCreated() { accountsCreated += 1 }
}

// MARK: - Server responses, in the SDK's wire format

enum EmbeddedAuthFixtures {
    static let identifyEmail: [String: Any] = ["action": "action:identify:email:v1"]
    static let challengeEmail: [String: Any] = ["action": "action:challenge:email:v1", "index": 1,
                                                "identifier": "s***@atko.email"]
    static let verifyEmail: [String: Any] = ["action": "action:verify:otp:v1", "channel": "email"]
    static let verifyTOTP: [String: Any] = ["action": "action:verify:otp:v1", "channel": "totp"]
    static let verifySMS: [String: Any] = ["action": "action:verify:otp:v1", "channel": "sms",
                                           "identifier": "+1***99"]
    static let verifyVoice: [String: Any] = ["action": "action:verify:otp:v1", "channel": "voice",
                                             "identifier": "+1***99"]
    static let challengePush: [String: Any] = ["action": "action:challenge:push:v1", "index": 0,
                                               "name": "Sudhanshu's iPhone"]
    static let identifyPhone: [String: Any] = ["action": "action:identify:phone:v1"]
    static let verifyRecoveryCode: [String: Any] = ["action": "action:verify:recovery-code:v1"]
    static func confirmRecoveryCode(newCode: String = "N47HCYSDHRKWWSLJONYEQ7LXLV5XEMC5") -> [String: Any] {
        ["action": "action:confirm:recovery-code:v1", "new_code": newCode]
    }
    /// The sign-up offer: which identifiers the connection takes, and whether each is required. `nil` leaves it out.
    /// `password` is whether the connection also collects a password (required or not); `nil` collects none.
    static func signup(email: Bool? = true, phone: Bool? = nil, password: Bool? = nil) -> [String: Any] {
        var identifiers: [String: Any] = [:]
        if let email { identifiers["email"] = ["required": email] }
        if let phone { identifiers["phone_number"] = ["required": phone] }
        var entry: [String: Any] = ["action": "action:signup:v1", "identifiers": identifiers]
        if let password { entry["authentication_methods"] = ["password": ["required": password]] }
        return entry
    }
    /// The last step of a sign-up.
    static let confirmSignup: [String: Any] = ["action": "action:signup:confirm:v1"]
    /// The last step of a sign-up that collects a password, with the rules the server sends as hints.
    static func confirmSignup(minLength: Int, characterTypes: [String] = ["lowercase", "number"]) -> [String: Any] {
        ["action": "action:signup:confirm:v1",
         "password_complexity_options": ["min_length": minLength, "character_types": characterTypes]]
    }
    static let identifyUsername: [String: Any] = ["action": "action:identify:username:v1"]
    static let verifyPassword: [String: Any] = ["action": "action:verify:password:v1"]

    static func challengePhone(index: Int = 0, masked: String = "(4**)***-*900",
                               methods: [String] = ["text", "voice"]) -> [String: Any] {
        ["action": "action:challenge:phone:v1", "index": index, "identifier": masked, "delivery_methods": methods]
    }

    static func verifyOob(pollInMs: Int = 2_000) -> [String: Any] {
        ["action": "action:verify:oob:v1", "poll_in_ms": pollInMs]
    }

    /// `insufficient_authorization` advertising `next`, optionally with a sub-reason.
    static func needs(_ next: [[String: Any]], subReason: String? = nil, customMessage: String? = nil)
        -> EmbeddedAuthError {
        var info: [String: Any] = ["error": "insufficient_authorization", "next": next]
        if let subReason { info["error_description"] = subReason }
        if let customMessage { info["custom_error_message"] = customMessage }
        return EmbeddedAuthError(info: info, statusCode: 403)
    }

    static func terminal(_ code: String, description: String, statusCode: Int = 403, customMessage: String? = nil)
        -> EmbeddedAuthError {
        var info: [String: Any] = ["error": code, "error_description": description]
        if let customMessage { info["custom_error_message"] = customMessage }
        return EmbeddedAuthError(info: info, statusCode: statusCode)
    }

    /// The request never reached the server.
    static var network: EmbeddedAuthError {
        EmbeddedAuthError(info: ["cause": URLError(.notConnectedToInternet)], statusCode: 0)
    }

    /// The SDK's local guard when no flow is active, worded as the SDK words it.
    static var noActiveSession: EmbeddedAuthError {
        EmbeddedAuthError(info: ["error": "no_active_session",
                                 "error_description": "No active embedded auth session. Call authorize() first."],
                          statusCode: 0)
    }

    /// The server's rate limit on a password or a code.
    static var rateLimited: EmbeddedAuthError {
        terminal("too_many_requests", description: "too_many_attempts", statusCode: 429)
    }
}

private extension Array {
    mutating func popFirst() -> Element? { isEmpty ? nil : removeFirst() }
}
