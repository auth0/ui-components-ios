@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// The authenticator app's code is asked on a sheet over the list: its presentation, its lock, the screen it draws and
/// the words on it.
@Suite
@MainActor
struct TotpFactorSheetTests {

    private let sut = TotpFactor(transport: ScriptedTotpTransport())

    @Test func theCodeIsAskedOnASheet() {
        #expect(sut.presentation == .sheet)
    }

    @Test func aCodeBeingChecked_locksTheSheet() {
        #expect(sut.isBusy(TotpChallengeModel(isVerifying: true, canSwitch: true)))
    }

    @Test func withNoList_aCodeBeingChecked_locksNothing_becauseItIsOnTheFullScreen() {
        // A busy factor with no list would make the Core draw a sheet over a list of one.
        #expect(!sut.isBusy(TotpChallengeModel(isVerifying: true, canSwitch: false)))
    }

    @Test func aCodeWaitingToBeTyped_doesNotLockTheSheet() {
        #expect(!sut.isBusy(TotpChallengeModel(isVerifying: false)))
        #expect(!sut.isBusy(TotpChallengeModel(isCodeRejected: true)))
    }

    @Test func aCodeThatCameBack_unlocksTheSheet_wrongOrUnreached() {
        // The user can try again or go back to the list.
        #expect(!sut.isBusy(TotpChallengeModel(isCodeRejected: true, canSwitch: true)))
        #expect(!sut.isBusy(TotpChallengeModel(requestError: .network, canSwitch: true)))
    }

    @Test func anotherFactorsModel_isNeverBusyHere() {
        #expect(!sut.isBusy(PhoneCodeChallengeModel(destination: "x", isVerifying: true)))
    }

    @Test func itIsNotSomethingBeingSetUp() {
        #expect(!sut.isEnrollment, "it checks a code the user has; the list shows it as a way to verify")
    }

    @Test func itIsNotTallSheet_becauseItHoldsOneFieldAndAButton() {
        #expect(!sut.wantsTallSheet(TotpChallengeModel(canSwitch: true)))
    }

    // MARK: Which screen

    @Test(arguments: [(true, TotpSurface.sheet), (false, TotpSurface.screen)])
    func theCodeIsDrawnOnASheet_onlyWithAListBehindIt(canSwitch: Bool, surface: TotpSurface) {
        #expect(TotpSurface(for: TotpChallengeModel(canSwitch: canSwitch)) == surface)
    }

    @Test func theStandardView_isTheSheetWithAList_andTheFullScreenWithout() {
        let sheet = sut.standardView(for: TotpChallengeModel(canSwitch: true), messages: .default)
        let screen = sut.standardView(for: TotpChallengeModel(canSwitch: false), messages: .default)

        #expect(sheet.map(drawnType) == "MfaTotpChallengeSheet")
        #expect(screen.map(drawnType) == "MfaTotpChallengeScreen")
    }

    /// The type of the view an `AnyView` holds, by name.
    private func drawnType(_ view: AnyView) -> String {
        let storage = Mirror(reflecting: view).children.first?.value
        let name = storage.map { String(describing: type(of: $0)) } ?? ""
        return ["MfaTotpChallengeSheet", "MfaTotpChallengeScreen"].first(where: name.contains) ?? name
    }

    @Test func itHasNoScreenForAnotherFactorsModel() {
        #expect(sut.standardView(for: PhoneCodeChallengeModel(destination: "x"), messages: .default) == nil)
    }

    // MARK: Words

    @Test func itsWords_matchTheDesign() {
        let words = MfaMessages.default.totpChallenge
        #expect(words.title == "Enter the 6-digit code")
        #expect(words.subtitle == "Open your authenticator app to see the code.")
        #expect(words.verify == "Continue")
    }

    @Test func theSheetsCloseButton_hasAWordOfItsOwn_thatCanBeChanged() {
        #expect(MfaMessages.default.totpChallenge.close == "Close")

        let changed = MfaMessages.default.with { $0.totpChallenge.close = "Dismiss" }
        #expect(changed.totpChallenge.close == "Dismiss")
        #expect(changed.totpChallenge.subtitle == MfaMessages.default.totpChallenge.subtitle, "the rest is unchanged")
    }

    @Test func theSubtitle_canBeChangedForABrandWithItsOwnApp() {
        let changed = MfaMessages.default.with { $0.totpChallenge.subtitle = "Open Acme Authenticator." }
        #expect(changed.totpChallenge.subtitle == "Open Acme Authenticator.")
        #expect(changed.totpChallenge.title == "Enter the 6-digit code")
    }
}
