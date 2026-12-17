import Foundation

/// POC (option C): a word that is either the app's own text or the key of a catalog entry that is looked up when the
/// word is read, so a language change after the messages were made still reaches it.
enum MfaWord: Sendable {
    case literal(String)
    case key(String)

    /// The text now.
    var text: String {
        switch self {
        case let .literal(text): return text
        case let .key(key): return Auth0Strings.current(key)
        }
    }
}

/// A title with a line of explanation.
public struct MfaHeaderMessage: Sendable {
    private var titleWord: MfaWord
    private var descriptionWord: MfaWord

    /// The first line of text.
    public var title: String {
        get { titleWord.text }
        set { titleWord = .literal(newValue) }
    }
    /// The explanation under the title.
    public var description: String {
        get { descriptionWord.text }
        set { descriptionWord = .literal(newValue) }
    }

    /// Creates a title with an explanation.
    ///
    /// - Parameters:
    ///   - title: The first line of text.
    ///   - description: The explanation under the title.
    public init(title: String, description: String) {
        titleWord = .literal(title)
        descriptionWord = .literal(description)
    }

    /// The SDK's own words, looked up when they are read.
    init(titleKey: String, descriptionKey: String) {
        titleWord = .key(titleKey)
        descriptionWord = .key(descriptionKey)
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

    /// Resolved when asked for, so a language change since the last flow is picked up.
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
            public var challenge = MfaHeaderMessage(
                titleKey: "mfa.authenticatorList.headers.challenge.title",
                descriptionKey: "mfa.authenticatorList.headers.challenge.description")
            /// When the user is setting up a factor, as at the end of sign-up.
            public var enroll = MfaHeaderMessage(
                titleKey: "mfa.authenticatorList.headers.enroll.title",
                descriptionKey: "mfa.authenticatorList.headers.enroll.description")
            /// After a successful factor, when the policy asks for another.
            public var challengeAdditional = MfaHeaderMessage(
                titleKey: "mfa.authenticatorList.headers.challengeAdditional.title",
                descriptionKey: "mfa.authenticatorList.headers.challengeAdditional.description")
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
        @Auth0Word("mfa.loading.accessibilityLabel") public var accessibilityLabel: String

        /// Creates the default words.
        public init() {}
    }

    /// The words for each way a flow can end badly, one entry per ``MfaError``.
    public struct Errors: Sendable {
        /// Creates the default words.
        public init() {}

        /// The user cancelled. No screen shows this; it is here so you can word your own.
        public var cancelled = MfaHeaderMessage(
            titleKey: "mfa.errors.cancelled.title",
            descriptionKey: "mfa.errors.cancelled.description")
        /// The request expired before it was answered.
        public var tokenExpired = MfaHeaderMessage(
            titleKey: "mfa.errors.tokenExpired.title",
            descriptionKey: "mfa.errors.tokenExpired.description")
        /// The sign-in session ended or was already used.
        public var tokenInvalid = MfaHeaderMessage(
            titleKey: "mfa.errors.tokenInvalid.title",
            descriptionKey: "mfa.errors.tokenInvalid.description")
        /// The user denied the request on their device.
        public var rejected = MfaHeaderMessage(
            titleKey: "mfa.errors.rejected.title",
            descriptionKey: "mfa.errors.rejected.description")
        /// The server stopped the flow after too many wrong attempts.
        public var tooManyAttempts = MfaHeaderMessage(
            titleKey: "mfa.errors.tooManyAttempts.title",
            descriptionKey: "mfa.errors.tooManyAttempts.description")
        /// None of the user's factors can be used here. The MFA screens don't show this: Embedded Login shows its own
        /// "not available" screen, or the app routes the user from `onMfaError`. It is here so you can word your own.
        public var noEligibleFactors = MfaHeaderMessage(
            titleKey: "mfa.errors.noEligibleFactors.title",
            descriptionKey: "mfa.errors.noEligibleFactors.description")
        /// The request never reached the server.
        public var network = MfaHeaderMessage(
            titleKey: "mfa.errors.network.title",
            descriptionKey: "mfa.errors.network.description")
        /// The user was verified, but the sign-in could not be saved on this device.
        public var credentialsNotSaved = MfaHeaderMessage(
            titleKey: "mfa.errors.credentialsNotSaved.title",
            descriptionKey: "mfa.errors.credentialsNotSaved.description")
        /// Anything else. A message the error carries is shown in place of the description.
        public var unexpected = MfaHeaderMessage(
            titleKey: "mfa.errors.unexpected.title",
            descriptionKey: "mfa.errors.unexpected.description")
        /// The error screen's exit in Embedded Login.
        @Auth0Word("mfa.errors.startOver") public var startOver: String
        /// The error screen's exit in a step-up sheet.
        @Auth0Word("mfa.errors.close") public var close: String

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
