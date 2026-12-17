import SwiftUI

/// Setting up a phone for texted codes, as a factor: how it is worded in the list, the session that runs it, and its
/// screens. It reaches the server only through `PhoneEnrollmentTransport`.
@MainActor
struct PhoneEnrollmentFactor: MfaFactor {
    private let transport: PhoneEnrollmentTransport
    private let policy: PhoneEnrollmentPolicy
    /// One for the life of the factor, so closing the sheet and opening it again can't skip the wait after a code.
    private let ledger: PhoneEnrollmentSendLedger

    init(transport: PhoneEnrollmentTransport, policy: PhoneEnrollmentPolicy = .default,
         ledger: PhoneEnrollmentSendLedger? = nil) {
        self.transport = transport
        self.policy = policy
        self.ledger = ledger ?? PhoneEnrollmentSendLedger()
    }

    var id: MfaFactorID { .phoneEnrollment }

    /// Same place as a texted code.
    var rank: Int { 40 }

    var isEnrollment: Bool { true }

    /// Its questions are short and are asked over the list the user chose it from.
    var presentation: MfaFactorPresentation { .sheet }

    func isBusy(_ model: any MfaFactorModel) -> Bool {
        (model as? PhoneEnrollmentModel)?.isSending ?? PhoneEnrollmentCodeStage.isBusy(model)
    }

    func row(for offer: MfaFactorOffer, messages: MfaMessages) -> MfaFactorRowContent {
        let copy = messages.phoneEnrollment.row
        // A handset icon and "Set up", as on the other ways to set up.
        return MfaFactorRowContent(title: copy.title, subtitle: copy.description, icon: nil, systemImage: "phone",
                                   actionTitle: messages.phoneEnrollment.rowAction)
    }

    func makeSession(for offer: MfaFactorOffer, host: MfaFactorHost,
                     environment: MfaFactorEnvironment) -> MfaFactorSession {
        PhoneEnrollmentSession(factor: id, transport: transport, policy: policy, clock: environment.clock, host: host,
                               ledger: ledger)
    }

    /// The number step, then the code step: both rise over the list on the same sheet.
    func standardView(for model: any MfaFactorModel, messages: MfaMessages) -> AnyView? {
        if let number = model as? PhoneEnrollmentModel {
            return AnyView(PhoneEnrollmentNumberSheet(model: number, messages: messages))
        }
        return PhoneEnrollmentCodeStage.view(for: model, messages: messages)
    }
}
