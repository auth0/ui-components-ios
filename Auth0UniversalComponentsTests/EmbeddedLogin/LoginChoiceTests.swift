@testable import Auth0UniversalComponents
import SwiftUI
import Testing

/// How the choices (text message or call) are laid out, decided without drawing them.
@Suite
struct LoginChoiceTests {

    @Test(arguments: [DynamicTypeSize.xSmall, .medium, .large, .xxxLarge])
    func atOrdinarySizes_theyAreSideBySide(size: DynamicTypeSize) {
        #expect(!LoginChoiceGroup<String>.stacksVertically(at: size))
    }

    @Test(arguments: [DynamicTypeSize.accessibility1, .accessibility3, .accessibility5])
    func atAccessibilitySizes_theyAreOneUnderTheOther(size: DynamicTypeSize) {
        #expect(LoginChoiceGroup<String>.stacksVertically(at: size))
    }
}
