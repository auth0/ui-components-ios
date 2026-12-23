@testable import Auth0UniversalComponents
import Foundation
import SwiftUI
import Testing

/// The Edit link inside a line of text: it is marked as a link, and a tap on it comes back as "Edit".
@Suite
struct LoginEditableLineTests {

    @Test func anEnabledEdit_isALinkToTheEditURL_withItsTitle() {
        let label = LoginEditableLine.editLabel("Edit", isEnabled: true)

        #expect(String(label.characters) == "Edit")
        #expect(label.runs.map(\.link) == [LoginEditableLine.editURL])
    }

    @Test func aDisabledEdit_isPlainText_withNoLinkToTap() {
        let label = LoginEditableLine.editLabel("Edit", isEnabled: false)

        #expect(String(label.characters) == "Edit")
        #expect(label.runs.map(\.link) == [nil])
    }

    @Test func theTitleIsWhateverTheCallerSays() {
        #expect(String(LoginEditableLine.editLabel("Modifier", isEnabled: true).characters) == "Modifier")
    }

    @Test func aTapOnTheLink_runsEdit_once_andIsHandled() throws {
        let link = try #require(LoginEditableLine.editLabel("Edit", isEnabled: true).runs.first?.link)
        var edits = 0

        let result = LoginEditableLine.handle(link, onEdit: { edits += 1 })

        #expect(edits == 1, "the URL that the AttributedString carries is the one the handler recognises")
        #expect(result)
    }

    @Test func anyOtherLink_isLeftToTheSystem_andEditDoesNotRun() throws {
        let other = try #require(URL(string: "https://example.com"))
        var edits = 0

        let result = LoginEditableLine.handle(other, onEdit: { edits += 1 })

        #expect(edits == 0)
        #expect(!result)
    }

    @Test func theEditURL_isARealURL_notTheFallback() {
        #expect(LoginEditableLine.editURL.absoluteString == "auth0-login-line:edit")
    }
}
