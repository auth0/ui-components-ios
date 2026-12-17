import SwiftUI

/// A recovery code, as a factor: how it is ordered and worded in the list, the session that runs it, and its screen. It
/// reaches the server only through `RecoveryCodeTransport`.
@MainActor
struct RecoveryCodeFactor: MfaFactor {
    let id: MfaFactorID
    /// Last: it is the way in when nothing else is at hand, and using it replaces the code.
    let rank = 90
    private let transport: RecoveryCodeTransport
    /// Sets a recovery code up, as the end of an enrollment, instead of using one the user has.
    private let isSettingUp: Bool

    init(transport: RecoveryCodeTransport, settingUp: Bool = false) {
        self.transport = transport
        self.isSettingUp = settingUp
        id = settingUp ? .recoveryCodeEnrollment : .recoveryCode
    }

    func row(for offer: MfaFactorOffer, messages: MfaMessages) -> MfaFactorRowContent {
        let copy = messages.recoveryCodeChallenge.row
        return MfaFactorRowContent(title: copy.title, subtitle: copy.description, icon: "code")
    }

    func makeSession(for offer: MfaFactorOffer, host: MfaFactorHost,
                     environment: MfaFactorEnvironment) -> MfaFactorSession {
        RecoveryCodeSession(transport: transport, host: host, isSettingUp: isSettingUp)
    }

    /// Setting one up is a sheet over the list; checking one the user has fills the screen, like other code screens.
    var presentation: MfaFactorPresentation { isSettingUp ? .sheet : .screen }

    /// The code is shown once, so the sheet that shows it can't be swiped away before it is saved.
    func isBusy(_ model: any MfaFactorModel) -> Bool { isSettingUp }

    /// The code, what to do with it and a box to tick need more room than a number or a code does.
    func wantsTallSheet(_ model: any MfaFactorModel) -> Bool { isSettingUp }

    func standardView(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        guard let model = model as? RecoveryCodeChallengeModel else { return nil }
        return isSettingUp ? AnyView(MfaRecoveryCodeSetupSheet(model: model, messages: messages))
                           : AnyView(MfaRecoveryCodeScreen(model: model, messages: messages))
    }
}
