import SwiftUI

// Maps a `LoginStep` to a `ScreenPlan` and builds its screen. Input goes back via `RenderContext`.

/// What a screen needs from the host, without knowing about the coordinator.
struct RenderContext {
    /// What the additional step shows; set while the coordinator is on `.additionalStep`.
    var additionalStepView: AnyView?
    /// Pre-fills the identifier screens, so Back from code entry keeps what the user typed.
    var identifier: LoginIdentifier?
    /// Opens sign-up from the first screen's "Sign up" link; `nil` when the server didn't offer it.
    var signUp: (() -> Void)?
    var isSubmitting: Bool
    var inputError: AuthFailure?
    /// When a code may be asked for again for `identifier`; the code button on the password screen waits until then.
    var codeAvailableAt: Date?
    /// How a code is sent to `identifier` when it is asked for from the password screen; `nil` for an email.
    var usualCodeMethod: CodeDelivery?
    /// The first screen's passkey button.
    var passkey = PasskeySignIn()
    let dispatch: (LoginEvent) -> Void
    let resend: () -> Void
    let back: () -> Void
}

enum ScreenPlan: Equatable {
    case loading
    /// Asks for `channel`. `alternatives` are the other ways listed under "OR"; only the first screen has them.
    /// `isFirst` is false on a way's own screen, opened from the first one.
    case identifier(LoginChannel, alternatives: [LoginChannel] = [], isFirst: Bool = true)
    case otpCode(identifier: LoginIdentifier, sentTo: String? = nil, canUsePassword: Bool = false,
                 method: CodeDelivery = .text)
    case codeDelivery(identifier: LoginIdentifier, choice: DeliveryChoice, canUsePassword: Bool = false)
    case password(identifier: LoginIdentifier, canSendCode: Bool = false)
    case additionalStep
    case additionalStepUnavailable
    case authenticated
    case failed(message: String)
    case noMethods
}

extension ScreenPlan {
    /// Identifies the *screen*, ignoring inline payload, so payload changes don't transition.
    var transitionIdentity: String {
        switch self {
        case .loading:                   return "loading"
        case let .identifier(channel, _, _): return "identifier.\(channel)"
        case .codeDelivery:              return "codeDelivery"
        case .otpCode:                   return "otpCode"
        case .password:                  return "password"
        case .additionalStep:            return "additionalStep"
        case .additionalStepUnavailable: return "additionalStepUnavailable"
        case .authenticated:             return "authenticated"
        case .failed:                    return "failed"
        case .noMethods:                 return "noMethods"
        }
    }

    /// Whether `other` is the other way of finishing the same step: the code and the password for the same person.
    func isSibling(of other: ScreenPlan) -> Bool {
        switch (self, other) {
        case (.otpCode, .password), (.password, .otpCode), (.codeDelivery, .password), (.password, .codeDelivery):
            return true
        default: return false
        }
    }

    /// Compared across a change to pick a push (deeper) or pop (shallower).
    var navigationDepth: Int {
        switch self {
        case .loading:                                    return 0
        case let .identifier(_, _, isFirst):              return isFirst ? 1 : 2
        case .noMethods:                                  return 1
        case .codeDelivery:                               return 3
        case .otpCode, .password:                         return 4
        case .additionalStep, .additionalStepUnavailable: return 5
        case .authenticated, .failed:                     return 6
        }
    }
}

struct LoginRenderer {

    /// - Parameter channels: The ways the tenant offers, in its order; the first is the starting screen.
    func plan(for step: LoginStep, channels: [LoginChannel] = []) -> ScreenPlan {
        switch step {
        case .loading:                    return .loading
        case let .collectOTPIdentifier(channel):
            let isFirst = channel == channels.first ?? channel
            return .identifier(channel, alternatives: isFirst ? channels.filter { $0 != channel } : [],
                               isFirst: isFirst)
        case let .collectOTPCode(identifier, sentTo, canUsePassword, method):
            return .otpCode(identifier: identifier, sentTo: sentTo, canUsePassword: canUsePassword, method: method)
        case let .chooseCodeDelivery(identifier, choice, canUsePassword):
            return .codeDelivery(identifier: identifier, choice: choice, canUsePassword: canUsePassword)
        case let .collectPassword(identifier, canSendCode):
            return .password(identifier: identifier, canSendCode: canSendCode)
        case .additionalStep:             return .additionalStep
        case .additionalStepUnavailable:  return .additionalStepUnavailable
        case .authenticated:              return .authenticated
        case let .failed(message):        return .failed(message: message)
        case .noMethodsAvailable:         return .noMethods
        }
    }

    @ViewBuilder
    func view(for plan: ScreenPlan, context ctx: RenderContext) -> some View {
        switch plan {
        case .loading:
            LoginLoadingScreen()

        case let .identifier(channel, alternatives, isFirst):
            identifierScreen(channel, alternatives: alternatives, isFirst: isFirst, context: ctx)

        case let .codeDelivery(identifier, choice, canUsePassword):
            deliveryScreen(identifier, choice, canUsePassword: canUsePassword, context: ctx)

        case let .otpCode(identifier, sentTo, canUsePassword, method):
            codeScreen(identifier, sentTo: sentTo, canUsePassword: canUsePassword, method: method, context: ctx)

        case let .password(identifier, canSendCode):
            LoginPasswordScreen(
                username: identifier.displayValue,
                identifierLabel: identifier.channel.fieldLabel,
                isLoading: ctx.isSubmitting,
                errorMessage: ctx.inputError?.message(for: identifier.channel),
                onContinue: { ctx.dispatch(.submitPassword($0)) },
                onEdit: ctx.back,
                onSendCode: canSendCode ? { ctx.dispatch(.sendCodeInstead) } : nil,
                sendCodeTitle: identifier.channel.sendCodeTitle(by: ctx.usualCodeMethod),
                sendCodeIcon: identifier.channel.continueIcon,
                sendCodeAvailableAt: ctx.codeAvailableAt
            )

        case .additionalStep:
            additionalStepScreen(context: ctx)

        case .additionalStepUnavailable:
            LoginAdditionalStepUnavailableScreen { ctx.dispatch(.restart) }

        case .authenticated:
            LoginSuccessScreen()

        case let .failed(message):
            LoginErrorScreen(message: message) { ctx.dispatch(.retry) }

        case .noMethods:
            LoginNoMethodsScreen(onBack: ctx.back)
        }
    }

    @ViewBuilder
    private func additionalStepScreen(context ctx: RenderContext) -> some View {
        if let view = ctx.additionalStepView { view } else { LoginLoadingScreen() }
    }

    private func deliveryScreen(_ identifier: LoginIdentifier, _ choice: DeliveryChoice, canUsePassword: Bool,
                                context ctx: RenderContext) -> some View {
        LoginCodeDeliveryScreen(
            sentTo: choice.destination,
            ways: choice.ways,
            isLoading: ctx.isSubmitting,
            errorMessage: ctx.inputError?.message(for: identifier.channel),
            onEdit: ctx.back,
            onContinue: { ctx.dispatch(.chooseCodeDelivery($0)) },
            onUsePassword: canUsePassword ? { ctx.dispatch(.usePasswordInstead) } : nil,
            usePasswordIcon: LoginChannel.password.continueIcon
        )
    }

    private func codeScreen(_ identifier: LoginIdentifier, sentTo: String?, canUsePassword: Bool, method: CodeDelivery,
                            context ctx: RenderContext) -> some View {
        LoginCodeScreen(
            subtitle: method.subtitle(for: sentTo ?? identifier.value),
            isLoading: ctx.isSubmitting,
            errorMessage: ctx.inputError?.message(for: identifier.channel),
            isCodeExpired: ctx.inputError?.needsNewCode == true,
            onVerify: { ctx.dispatch(.submitOTP(code: $0)) },
            onEdit: ctx.back,
            onResend: ctx.resend,
            resendTitle: method.resendTitle,
            onUsePassword: canUsePassword ? { ctx.dispatch(.usePasswordInstead) } : nil,
            usePasswordIcon: LoginChannel.password.continueIcon
        )
    }

    /// The first screen is the entry screen, whatever else is offered: the field and Continue, the way to sign-up when
    /// the server offered it, and "OR" with the other ways when the tenant has more than one. A way opened from it gets
    /// its own screen.
    @ViewBuilder
    private func identifierScreen(_ channel: LoginChannel, alternatives: [LoginChannel], isFirst: Bool,
                                  context ctx: RenderContext) -> some View {
        let prefill = ctx.identifier?.channel == channel ? ctx.identifier : nil
        let error = ctx.inputError?.message(for: channel)
        if isFirst {
            let first = Self.firstScreen(channel, context: ctx)
            LoginIdentifierScreen(channel: channel, alternatives: alternatives, prefill: prefill,
                                  isLoading: first.isLoading, errorMessage: first.fieldError,
                                  accountLink: ctx.signUp == nil ? nil : .signUp,
                                  onAccountLink: { ctx.signUp?() },
                                  passkey: first.passkey,
                                  onPasskey: { ctx.dispatch(.usePasskey) },
                                  onContinue: { ctx.dispatch(.submitIdentifier($0)) },
                                  onChoose: { ctx.dispatch(.chooseChannel($0)) })
        } else {
            switch channel {
            case .email:
                LoginEmailScreen(email: prefill?.value ?? "", isLoading: ctx.isSubmitting, errorMessage: error) {
                    ctx.dispatch(.submitIdentifier(.email($0)))
                }
            case .phone:
                LoginPhoneScreen(number: prefill?.value ?? "", isLoading: ctx.isSubmitting, errorMessage: error) {
                    ctx.dispatch(.submitIdentifier(.phone($0)))
                }
            case .password:
                LoginUsernameScreen(username: prefill?.value ?? "", isLoading: ctx.isSubmitting, errorMessage: error) {
                    ctx.dispatch(.submitIdentifier(.username($0)))
                }
            }
        }
    }
}

/// What the first screen shows of the login's state.
struct FirstScreenState: Equatable {
    /// Continue spins: only for its own request, not for the passkey's.
    var isLoading: Bool
    /// The error under the field.
    var fieldError: String?
    /// The passkey button, with its own error; `nil` when there is none.
    var passkey: LoginPasskeyOption?
}

extension LoginRenderer {
    /// A passkey's failure goes under its button while there is one, and under the field once the button has gone;
    /// any other error goes under the field.
    static func firstScreen(_ channel: LoginChannel, context ctx: RenderContext) -> FirstScreenState {
        let error = ctx.inputError?.message(for: channel)
        let underPasskey = ctx.inputError?.isPasskeyFailure == true && ctx.passkey.isAvailable
        return FirstScreenState(
            isLoading: ctx.isSubmitting && !ctx.passkey.isInProgress,
            fieldError: underPasskey ? nil : error,
            passkey: ctx.passkey.isAvailable
                ? LoginPasskeyOption(isLoading: ctx.passkey.isInProgress, errorMessage: underPasskey ? error : nil)
                : nil)
    }
}

extension CodeDelivery {
    /// Under the title of the code screen: where the code is from, or who is calling.
    func subtitle(for destination: String) -> String {
        switch self {
        case .email, .text: return Auth0Strings.current("login.code.subtitle.from", destination)
        case .voice: return Auth0Strings.current("login.code.subtitle.calling", destination)
        }
    }

    /// What the resend button says for a code sent this way; `nil` is "Resend Code".
    var resendTitle: String? {
        switch self {
        case .email, .text: return nil
        case .voice: return Auth0Strings.current("login.code.callAgain")
        }
    }
}
