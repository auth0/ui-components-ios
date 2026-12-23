import SwiftUI

/// The code from an authenticator app, as a factor: how it is ordered and worded in the list, the session that runs
/// it, and its screens (a sheet over the list, or the full screen when there is no list). It reaches the server only
/// through `TotpTransport`.
@MainActor
struct TotpFactor: MfaFactor {
    let id = MfaFactorID.totp
    /// After push (20): an approval on a registered device can't be phished, a typed code can. Before a phone code
    /// (40): the code never travels over the phone network.
    let rank = 30
    private let transport: TotpTransport

    init(transport: TotpTransport) {
        self.transport = transport
    }

    func row(for offer: MfaFactorOffer, messages: MfaMessages) -> MfaFactorRowContent {
        let copy = messages.totpChallenge.row
        return MfaFactorRowContent(title: copy.title, subtitle: copy.description, icon: "totp")
    }

    func makeSession(for offer: MfaFactorOffer, host: MfaFactorHost,
                     environment: MfaFactorEnvironment) -> MfaFactorSession {
        TotpSession(transport: transport, host: host)
    }

    /// The code is asked on a sheet over the list the user chose it from, as in the design.
    var presentation: MfaFactorPresentation { .sheet }

    /// A code being checked can't be walked away from: the sheet is locked until the answer comes, like the phone code
    /// step. A wrong code or a lost connection unlocks it, so the user can try again or go back to the list. With no
    /// list the code is on the full screen, which has nothing to lock; and a busy factor with no list would make the
    /// Core flip that screen to a sheet over a list of one, so only a code on a sheet is ever busy.
    func isBusy(_ model: any MfaFactorModel) -> Bool {
        guard let model = model as? TotpChallengeModel else { return false }
        return TotpSurface(for: model) == .sheet && model.isVerifying
    }

    /// The sheet's content when there is a list to go back to, and the full screen when there is not: the Core fills
    /// the screen for a sheet factor with no list behind it, and the two must agree on which it is.
    func standardView(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        guard let model = model as? TotpChallengeModel else { return nil }
        switch TotpSurface(for: model) {
        case .sheet: return AnyView(MfaTotpChallengeSheet(model: model, messages: messages))
        case .screen: return AnyView(MfaTotpChallengeScreen(model: model, messages: messages))
        }
    }
}

/// Where the code is drawn, and so whether anything is locked. The one rule for both: the Core puts a sheet factor on
/// a sheet only when there is a list behind it (`canSwitch`), and fills the screen otherwise.
enum TotpSurface: Equatable {
    /// The sheet's content, over the factor list.
    case sheet
    /// The whole screen: a menu of one has no list to rise over.
    case screen

    init(for model: TotpChallengeModel) {
        self = model.canSwitch ? .sheet : .screen
    }
}
