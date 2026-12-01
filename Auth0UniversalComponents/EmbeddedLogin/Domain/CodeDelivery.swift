import Auth0

/// How a one-time code reaches the user, for sign-in and sign-up alike. A phone that takes both can be sent a text and
/// called; an email address is only ever emailed.
enum CodeDelivery: CaseIterable, Hashable, Sendable {
    case email
    case text
    case voice

    init(_ method: PhoneDeliveryMethod) {
        switch method {
        case .text: self = .text
        case .voice: self = .voice
        }
    }

    /// The way the server's code prompt for a phone names; `nil` for any other channel.
    init?(phoneChannel channel: OtpChannel) {
        switch channel {
        case .sms: self = .text
        case .voice: self = .voice
        case .email, .totp: return nil
        }
    }

    /// What the SDK calls this way of reaching a phone; `nil` for an email, which isn't one.
    var phoneMethod: PhoneDeliveryMethod? {
        switch self {
        case .email: return nil
        case .text: return .text
        case .voice: return .voice
        }
    }

    /// The channel the server's prompt for a code sent this way names.
    var channel: OtpChannel {
        switch self {
        case .email: return .email
        case .text: return .sms
        case .voice: return .voice
        }
    }
}
