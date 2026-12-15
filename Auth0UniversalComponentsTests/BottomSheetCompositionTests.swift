@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// The sheet can be put together the ways its callers need, and each way builds. What it looks like is for the
/// previews; this keeps every initializer in use, so one can't be removed or break without a test saying so.
@MainActor
@Suite
struct BottomSheetCompositionTests {

    @Test func aFormSheet_withCloseAndFooter_builds() {
        _ = Auth0BottomSheet(title: Text("t"), subtitle: Text("s"), closeLabel: Text("c"), isCloseDisabled: true,
                             onClose: {}, content: { Text("body") }, footer: { Text("footer") })
    }

    @Test func aSheetWithClose_andNoFooter_builds() {
        _ = Auth0BottomSheet(title: Text("t"), closeLabel: Text("c"), onClose: {}, content: { Text("body") })
    }

    @Test func aListOfChoices_withNeitherCloseNorFooter_builds() {
        _ = Auth0BottomSheet(title: Text("t")) { Auth0BottomSheetOptions([]) }
    }

    @Test func aSheetWithNoTitle_builds() {
        _ = Auth0BottomSheet { Text("just rows") }
    }

    @Test func anOption_carriesItsWordsAndItsAction() {
        var picked = 0
        let option = Auth0BottomSheetOption(id: "a", systemImage: "phone", title: Text("t"), subtitle: nil,
                                            action: { picked += 1 })

        option.action()

        #expect(picked == 1)
        #expect(option.isEnabled, "a row is usable unless it says it isn't")
        #expect(Auth0BottomSheetOptions([option]).options.map(\.id) == ["a"])
    }
}
