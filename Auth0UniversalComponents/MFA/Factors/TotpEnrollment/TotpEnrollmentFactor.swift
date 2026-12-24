import SwiftUI

/// Setting up an authenticator app, as a factor: how it is ordered and worded in the list, the session that runs it,
/// and its sheet. It reaches the server only through `TotpEnrollmentTransport`.
@MainActor
struct TotpEnrollmentFactor: MfaFactor {
    let id = MfaFactorID.totpEnrollment
    /// Before a texted code (40): the code never travels over the phone network. After checking a code (30).
    let rank = 35
    private let transport: TotpEnrollmentTransport

    init(transport: TotpEnrollmentTransport) {
        self.transport = transport
    }

    var isEnrollment: Bool { true }

    /// The key and the code are asked over the list the user chose it from.
    var presentation: MfaFactorPresentation { .sheet }

    /// A request in flight can't be walked away from. Otherwise the user can go back and pick another way.
    func isBusy(_ model: any MfaFactorModel) -> Bool {
        (model as? TotpEnrollmentModel)?.isBusy ?? false
    }

    /// The QR code, the key and the code each fit their content, so the sheet grows to it instead of scrolling.
    func wantsFittedSheet(_ model: any MfaFactorModel) -> Bool { true }

    func row(for offer: MfaFactorOffer, messages: MfaMessages) -> MfaFactorRowContent {
        let copy = messages.totpEnrollment
        return MfaFactorRowContent(title: copy.row.title, subtitle: copy.row.description, icon: "totp",
                                   actionTitle: copy.rowAction)
    }

    func makeSession(for offer: MfaFactorOffer, host: MfaFactorHost,
                     environment: MfaFactorEnvironment) -> MfaFactorSession {
        TotpEnrollmentSession(transport: transport, host: host)
    }

    func standardView(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        guard let model = model as? TotpEnrollmentModel else { return nil }
        return AnyView(MfaTotpEnrollmentSheet(model: model, messages: messages))
    }
}
