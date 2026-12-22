import Foundation

/// A title with a line of explanation.
public struct MfaHeaderMessage: Sendable {
    /// The first line of text.
    public var title: Auth0Text
    /// The explanation under the title.
    public var description: Auth0Text

    /// Creates a title with an explanation.
    ///
    /// - Parameters:
    ///   - title: The first line of text.
    ///   - description: The explanation under the title.
    public init(title: Auth0Text, description: Auth0Text) {
        self.title = title
        self.description = description
    }
}

// swiftlint:disable nesting cyclomatic_complexity

/// A factor's copy. A factor defines one of these and exposes it as a computed property on `MfaMessages`, so the
/// Core's copy tree never has to know the factor exists.
public protocol MfaFactorMessages: Sendable {
    /// Unique per factor.
    static var key: String { get }
    /// The words used until the app changes them.
    static var defaults: Self { get }
}

/// The copy for every MFA screen, as a typed tree. Override any leaf; the rest keeps its default.
///
/// ```swift
/// let messages = MfaMessages.default.with {
///     $0.authenticatorList.headers.challengeAdditional.title = "One more step"
///     $0.pushChallenge.description = { device in "Approve the request on \(device)." }
/// }
/// ```
///
/// The Core owns the list headers, the loading label and the errors. Each factor adds its own branch (for example
/// `pushChallenge`) with an extension, so a new factor needs no change here. Strings that depend on a value are
/// functions, not templates. The tree is the same on Android.
public struct MfaMessages: Sendable {
    /// The headings of the factor list.
    public var authenticatorList = AuthenticatorList()
    /// The words shown while the flow is working.
    public var loading = Loading()
    /// The words for every way a flow can end badly.
    public var errors = Errors()
    private var factorMessages: [String: any Sendable] = [:]

    /// Creates the default words.
    public init() {}

    /// The SDK's words. They are looked up when a screen draws, so they follow the language in use.
    public static var `default`: MfaMessages { MfaMessages() }

    /// A copy with `edit` applied.
    public func with(_ edit: (inout MfaMessages) -> Void) -> MfaMessages {
        var copy = self
        edit(&copy)
        return copy
    }

    /// A factor's copy, or its defaults until it is changed.
    public subscript<Messages: MfaFactorMessages>(_ type: Messages.Type) -> Messages {
        get { (factorMessages[Messages.key] as? Messages) ?? Messages.defaults }
        set { factorMessages[Messages.key] = newValue }
    }
}

// MARK: - Factor list

extension MfaMessages {
    /// The words of the factor list.
    public struct AuthenticatorList: Sendable {
        /// Creates the default words.
        public init() {}

        /// The two headings the factor list can have.
        public struct Headers: Sendable {
            /// Creates the default words.
            public init() {}

            /// Round one.
            public var challenge = MfaHeaderMessage(title: .mfa.authenticatorList.headers.challenge.title,
                description: .mfa.authenticatorList.headers.challenge.description)
            /// When the user is setting up a factor, as at the end of sign-up.
            public var enroll = MfaHeaderMessage(title: .mfa.authenticatorList.headers.enroll.title,
                description: .mfa.authenticatorList.headers.enroll.description)
            /// After a successful factor, when the policy asks for another.
            public var challengeAdditional = MfaHeaderMessage(
                title: .mfa.authenticatorList.headers.challengeAdditional.title,
                description: .mfa.authenticatorList.headers.challengeAdditional.description)
        }

        /// The factor list's headings.
        public var headers = Headers()
    }
}

// MARK: - Loading and errors

extension MfaMessages {
    /// The loading step has no screen of its own to brand; this is what VoiceOver reads.
    public struct Loading: Sendable {
        /// What VoiceOver reads while the flow is loading.
        public var accessibilityLabel: Auth0Text = .mfa.loading.accessibilityLabel

        /// Creates the default words.
        public init() {}
    }

    /// The words for each way a flow can end badly, one entry per ``MfaError``.
    public struct Errors: Sendable {
        /// Creates the default words.
        public init() {}

        /// The user cancelled. No screen shows this; it is here so you can word your own.
        public var cancelled = MfaHeaderMessage(title: .mfa.errors.cancelled.title,
            description: .mfa.errors.cancelled.description)
        /// The request expired before it was answered.
        public var tokenExpired = MfaHeaderMessage(title: .mfa.errors.tokenExpired.title,
            description: .mfa.errors.tokenExpired.description)
        /// The sign-in session ended or was already used.
        public var tokenInvalid = MfaHeaderMessage(title: .mfa.errors.tokenInvalid.title,
            description: .mfa.errors.tokenInvalid.description)
        /// The user denied the request on their device.
        public var rejected = MfaHeaderMessage(title: .mfa.errors.rejected.title,
            description: .mfa.errors.rejected.description)
        /// The server stopped the flow after too many wrong attempts.
        public var tooManyAttempts = MfaHeaderMessage(title: .mfa.errors.tooManyAttempts.title,
            description: .mfa.errors.tooManyAttempts.description)
        /// None of the user's factors can be used here. The MFA screens don't show this: Embedded Login shows its own
        /// "not available" screen, or the app routes the user from `onMfaError`. It is here so you can word your own.
        public var noEligibleFactors = MfaHeaderMessage(title: .mfa.errors.noEligibleFactors.title,
            description: .mfa.errors.noEligibleFactors.description)
        /// The request never reached the server.
        public var network = MfaHeaderMessage(title: .mfa.errors.network.title,
            description: .mfa.errors.network.description)
        /// The user was verified, but the sign-in could not be saved on this device.
        public var credentialsNotSaved = MfaHeaderMessage(title: .mfa.errors.credentialsNotSaved.title,
            description: .mfa.errors.credentialsNotSaved.description)
        /// Anything else. A message the error carries is shown in place of the description.
        public var unexpected = MfaHeaderMessage(title: .mfa.errors.unexpected.title,
            description: .mfa.errors.unexpected.description)
        /// The error screen's exit in Embedded Login.
        public var startOver: Auth0Text = .mfa.errors.startOver
        /// The error screen's exit in a step-up sheet.
        public var close: Auth0Text = .mfa.errors.close

        /// The copy for `error`. An `unexpected` error that carries its own message shows that instead.
        func message(for error: MfaError) -> MfaHeaderMessage {
            switch error {
            case .cancelled: return cancelled
            case .tokenExpired: return tokenExpired
            case .tokenInvalid: return tokenInvalid
            case .rejected: return rejected
            case .tooManyAttempts: return tooManyAttempts
            case .noEligibleFactors: return noEligibleFactors
            case .network: return network
            case .credentialsNotSaved: return credentialsNotSaved
            case .presentationUnavailable: return unexpected
            case let .unexpected(message):
                guard let message else { return unexpected }
                return MfaHeaderMessage(title: unexpected.title, description: message)
            }
        }
    }
}

// swiftlint:enable nesting cyclomatic_complexity
