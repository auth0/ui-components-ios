@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// What an option row carries. How the sheet looks is for the previews.
@MainActor
@Suite
struct BottomSheetCompositionTests {

    @Test func anOption_carriesItsWordsAndItsAction() {
        var picked = 0
        let option = Auth0BottomSheetOption(id: "a", systemImage: "phone", title: Text("t"), subtitle: nil,
                                            action: { picked += 1 })

        option.action()

        #expect(picked == 1)
        #expect(option.isEnabled, "a row is usable unless it says it isn't")
        #expect(option.closesSheet, "a row closes the sheet, then runs, unless it says it keeps it up")
        #expect(Auth0BottomSheetOptions([option]).options.map(\.id) == ["a"])
    }
}
