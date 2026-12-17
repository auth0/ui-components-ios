import SwiftUI

/// The first screen when the tenant offers more than one way to sign in: the first way's form, with Continue under it,
/// then "OR" and a button for each other way. Choosing one opens that way's own screen. A passkey, when offered, is one
/// of the other ways: its button signs the user in from here.
struct LoginIdentifierScreen: View {
    let channel: LoginChannel
    let alternatives: [LoginChannel]
    let isLoading: Bool
    /// The server's error (e.g. the code couldn't be sent). Hidden once the user edits.
    let errorMessage: String?
    let onContinue: (LoginIdentifier) -> Void
    let onChoose: (LoginChannel) -> Void
    /// Replaces the title: sign-up's, say. `nil` is the login's own.
    let title: String?
    /// The way to the other flow, under Continue. `nil` offers none.
    let accountLink: LoginAccountLink?
    let onAccountLink: () -> Void
    /// "Continue with Passkey", first under "OR", with its error at the end of the buttons; `nil` offers none.
    let passkey: LoginPasskeyOption?
    let onPasskey: () -> Void

    @Environment(\.auth0Theme) private var theme
    @Environment(\.embeddedEntry) private var entryConfiguration
    @State private var email: String
    @State private var number: String
    @State private var country: Country?
    @State private var username: String

    /// - Parameter prefill: What the user last submitted on this screen, when they come back to it.
    init(channel: LoginChannel, alternatives: [LoginChannel], prefill: LoginIdentifier? = nil, isLoading: Bool = false,
         errorMessage: String? = nil, title: String? = nil, accountLink: LoginAccountLink? = nil,
         onAccountLink: @escaping () -> Void = {}, passkey: LoginPasskeyOption? = nil,
         onPasskey: @escaping () -> Void = {}, onContinue: @escaping (LoginIdentifier) -> Void,
         onChoose: @escaping (LoginChannel) -> Void = { _ in }) {
        self.channel = channel
        self.alternatives = alternatives
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.onContinue = onContinue
        self.onChoose = onChoose
        self.title = title
        self.accountLink = accountLink
        self.onAccountLink = onAccountLink
        self.passkey = passkey
        self.onPasskey = onPasskey
        _email = State(initialValue: prefill?.channel == .email ? prefill?.value ?? "" : "")
        // Set before the first render, so the phone form doesn't take it for an edit and hide `errorMessage`.
        let entry = LoginPhoneForm.startingEntry(for: prefill?.channel == .phone ? prefill?.value ?? "" : "")
        _country = State(initialValue: channel == .phone ? entry.country : nil)
        _number = State(initialValue: channel == .phone ? entry.number : "")
        _username = State(initialValue: prefill?.channel == .password ? prefill?.value ?? "" : "")
    }

    var body: some View {
        LoginEntryScaffold(title: resolvedTitle, form: AnyView(form), accountLink: accountLink,
                           isEnabled: !isBusy, onAccountLink: onAccountLink,
                           alternatives: otherWays.isEmpty ? nil : AnyView(alternativeButtons))
    }

    /// A way to sign in under "OR".
    enum OtherWay: Hashable {
        case channel(LoginChannel)
        case passkey
    }

    /// What goes under "OR": the passkey first (one tap, nothing to type), then the other ways in the tenant's order.
    static func otherWays(_ alternatives: [LoginChannel], passkey: Bool) -> [OtherWay] {
        (passkey ? [.passkey] : []) + alternatives.map(OtherWay.channel)
    }

    /// While the passkey's request runs, the form waits too (its field ignores input, Continue is off), with no
    /// spinner on Continue.
    static func formIgnoresInput(passkey: LoginPasskeyOption?) -> Bool { passkey?.isLoading == true }

    private var otherWays: [OtherWay] { Self.otherWays(alternatives, passkey: passkey != nil) }
    /// A request is in flight, from Continue or the passkey: everything waits.
    private var isBusy: Bool { isLoading || isPasskeyBusy }
    private var isPasskeyBusy: Bool { Self.formIgnoresInput(passkey: passkey) }

    /// Sign-up's own title when given; otherwise the login's: "Log in or sign up" when sign-up is offered, else the
    /// brand's, else the way's own.
    private var resolvedTitle: String {
        if let title { return title }
        if accountLink == .signUp { return entryConfiguration.messages.loginOrSignUpTitle }
        return entryConfiguration.messages.loginTitle ?? channel.title
    }

    private var alternativeButtons: some View {
        VStack(spacing: 0) {
            LoginMethodDivider()
                .padding(.bottom, theme.spacing.md)
            VStack(spacing: theme.spacing.sm) {
                ForEach(otherWays, id: \.self) { way in
                    switch way {
                    case let .channel(channel): alternativeButton(channel)
                    case .passkey:
                        if let passkey { LoginPasskeyButton(option: passkey, isEnabled: !isBusy, action: onPasskey) }
                    }
                }
            }
            // At the end of the buttons, so none of them moves when it shows.
            if let error = passkey?.errorMessage {
                LoginInlineError(error)
                    .padding(.top, theme.spacing.xs)
            }
        }
    }

    private func alternativeButton(_ alternative: LoginChannel) -> some View {
        LoginSecondaryButton(alternative.continueTitle, icon: alternative.continueWithIcon, isEnabled: !isBusy) {
            onChoose(alternative)
        }
    }

    @ViewBuilder
    private var form: some View {
        switch channel {
        case .email:
            LoginEmailForm(email: $email, isLoading: isLoading, serverError: errorMessage,
                           ignoresInput: isPasskeyBusy) {
                onContinue(.email($0))
            }
        case .phone:
            LoginPhoneForm(country: $country, number: $number, isLoading: isLoading, serverError: errorMessage,
                           ignoresInput: isPasskeyBusy) {
                onContinue(.phone($0))
            }
        case .password:
            LoginUsernameForm(username: $username, isLoading: isLoading, serverError: errorMessage,
                              ignoresInput: isPasskeyBusy) {
                onContinue(.username($0))
            }
        }
    }
}

// MARK: - Per-channel words

extension LoginChannel {
    /// The screen's title when this way is asked for.
    var title: String {
        switch self {
        case .email: return Auth0Strings.current("login.entry.email.title")
        case .phone: return Auth0Strings.current("login.entry.phone.title")
        case .password: return Auth0Strings.current("login.entry.username.title")
        }
    }

    /// The button that opens this way's screen.
    var continueTitle: String {
        switch self {
        case .email: return Auth0Strings.current("login.entry.email.continueWith")
        case .phone: return Auth0Strings.current("login.entry.phone.continueWith")
        case .password: return Auth0Strings.current("login.entry.username.continueWith")
        }
    }

    /// The label over this way's field, and over the row that shows what was typed in it on the screens after.
    var fieldLabel: String {
        switch self {
        case .email: return Auth0Strings.current("login.field.email")
        case .phone: return Auth0Strings.current("login.field.phone")
        case .password: return Auth0Strings.current("login.field.username")
        }
    }

    /// The password screen's way to a code, for an email or number the server offers both for. Its icon is
    /// `continueIcon`: the envelope or the phone.
    var sendCodeTitle: String {
        switch self {
        case .email: return Auth0Strings.current("login.sendCode.email")
        case .phone: return Auth0Strings.current("login.sendCode.phone")
        case .password: return Auth0Strings.current("login.sendCode.username")
        }
    }

    /// The same, for a number whose code goes by call: the button says what will happen.
    func sendCodeTitle(by method: CodeDelivery?) -> String {
        switch method {
        case .voice?: return self == .phone ? Auth0Strings.current("login.sendCode.voice") : sendCodeTitle
        case .text?, .email?, nil: return sendCodeTitle
        }
    }

    /// The asset behind `continueIcon`. A name that matches no asset draws nothing, so a test checks each exists.
    var iconAssetName: String {
        switch self {
        case .email: return "email"
        case .phone: return "phone"
        case .password: return "ic_uds_password"
        }
    }

    /// That button's icon, in the button's text color. The button fits it to its icon size.
    var continueIcon: Image {
        Image(iconAssetName, bundle: ResourceBundle.default).renderingMode(.template)
    }

    /// The asset behind `continueWithIcon`. The username way's button opens the username screen, so it shows a person
    /// rather than the password's key; the others show their own icon.
    var continueWithAssetName: String {
        switch self {
        case .email, .phone: return iconAssetName
        case .password: return "ic_username"
        }
    }

    /// The first screen's "Continue with …" icon, in the button's text color.
    var continueWithIcon: Image {
        Image(continueWithAssetName, bundle: ResourceBundle.default).renderingMode(.template)
    }
}

#Preview("Email only, sign-up offered") {
    LoginIdentifierScreen(channel: .email, alternatives: [], accountLink: .signUp, onContinue: { _ in })
}

#Preview("Sign-up entry, opened from the login") {
    LoginIdentifierScreen(channel: .email, alternatives: [], title: "Create your account", accountLink: .logIn,
                          onContinue: { _ in })
}

#Preview("Email first, phone offered") {
    LoginIdentifierScreen(channel: .email, alternatives: [.phone], onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Email first – send failed") {
    LoginIdentifierScreen(channel: .email, alternatives: [.phone], prefill: .email("sarah.doe@atko.email"),
                          errorMessage: AuthFailure.codeNotSent.message(for: .email),
                          onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Email first, password offered") {
    LoginIdentifierScreen(channel: .email, alternatives: [.password], onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Password first, email offered") {
    LoginIdentifierScreen(channel: .password, alternatives: [.email], onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Email first, phone, passkey and password offered") {
    LoginIdentifierScreen(channel: .email, alternatives: [.phone, .password], passkey: LoginPasskeyOption(),
                          onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Email and passkey only") {
    LoginIdentifierScreen(channel: .email, alternatives: [], passkey: LoginPasskeyOption(), onContinue: { _ in })
}

#Preview("Passkey failed") {
    LoginIdentifierScreen(channel: .email, alternatives: [.phone],
                          passkey: LoginPasskeyOption(errorMessage: AuthFailure.passkeyFailed.message(for: .email)),
                          onContinue: { _ in }, onChoose: { _ in })
}

#Preview("Phone first, email offered") {
    LoginIdentifierScreen(channel: .phone, alternatives: [.email], onContinue: { _ in }, onChoose: { _ in })
}
