@testable import Auth0UniversalComponents
import Foundation
import SwiftUI
import Testing

/// The lookup order, the default, placeholders and plurals in French, a live switch, `%`, and that two values never
/// share state.
///
/// The app's table is a folder of `.strings` and `.stringsdict` files written to a temporary directory: the files
/// Xcode compiles from a catalog, read by Foundation as an app's would be.
@Suite
struct Auth0StringsTests {

    /// An "app bundle" with a French table named `Test`, and an English one that has only some words.
    private static let appBundle: Bundle = {
        let name = "auth0-strings-\(UUID().uuidString).bundle"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let french = root.appendingPathComponent("fr.lproj")
        let arabic = root.appendingPathComponent("ar.lproj")
        try? FileManager.default.createDirectory(at: french, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: arabic, withIntermediateDirectories: true)
        let strings = """
        "mfa.errors.close" = "Fermer (app)";
        "test.greeting" = "Bonjour %1$@, il reste %2$lld essais";
        "test.reordered" = "%2$@ puis %1$@";
        "mfa.errors.startOver" = "mfa.errors.startOver";
        "test.percent" = "100 %% sûr";
        "test.percentArg" = "%@ à 100 %%";
        "test.nested" = "« %@ »";
        """
        let dict = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>test.seconds</key><dict>
          <key>NSStringLocalizedFormatKey</key><string>%#@value@</string>
          <key>value</key><dict>
            <key>NSStringFormatSpecTypeKey</key><string>NSStringPluralRuleType</string>
            <key>NSStringFormatValueTypeKey</key><string>lld</string>
            <key>one</key><string>%lld seconde</string>
            <key>many</key><string>%lld de secondes</string>
            <key>other</key><string>%lld secondes</string>
          </dict></dict></dict></plist>
        """
        try? strings.write(to: french.appendingPathComponent("Test.strings"), atomically: true, encoding: .utf8)
        try? dict.write(to: french.appendingPathComponent("Test.stringsdict"), atomically: true, encoding: .utf8)
        try? "\"mfa.errors.close\" = \"إغلاق\";".write(to: arabic.appendingPathComponent("Test.strings"),
                                                        atomically: true, encoding: .utf8)
        return Bundle(path: root.path)!
    }()

    private static let french = Auth0Strings(bundle: appBundle, table: "Test", language: "fr")

    /// A word of the test table, which the generated keys don't know.
    private static func word(_ key: String, _ arguments: Auth0Text.Argument...) -> Auth0Text {
        Auth0Text(key: key, arguments)
    }

    // MARK: - Lookup order

    @Test func theAppsTableInTheChosenLanguageWins() {
        #expect(Self.french(.mfa.errors.close) == "Fermer (app)")
    }

    @Test func aWordTheAppLacksFallsToTheSDKsEnglish() {
        // The app's table has no `mfa.errors.tokenInvalid.title`; a forced language does not fall back by itself.
        #expect(Self.french(.mfa.errors.tokenInvalid.title) == "Sign-in session ended.")
    }

    @Test func aTableEntryThatIsJustTheKeyIsNoWord() {
        // Xcode compiles the source language of a catalog with no words for it as `key = key`.
        #expect(Self.french(.mfa.errors.startOver) == "Start over")
    }

    @Test func anUnknownKeyComesBackAsItself() {
        #expect(Self.french(Self.word("nobody.defined.this")) == "nobody.defined.this")
        #expect(Auth0Strings.default(Self.word("nobody.defined.this")) == "nobody.defined.this")
    }

    @Test func aLanguageTheAppHasNoColumnForFallsToTheSDKsEnglishNotToFrench() {
        let german = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "de")
        #expect(german(.mfa.errors.close) == "Close")
        let english = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "en")
        #expect(english(.mfa.errors.close) == "Close")
    }

    @Test func aRegionalLanguageUsesItsBaseLanguageColumn() {
        let canadian = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "fr-CA")
        #expect(canadian(.mfa.errors.close) == "Fermer (app)")
        let underscore = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "fr_CA")
        #expect(underscore(.mfa.errors.close) == "Fermer (app)")
    }

    @Test func aTableNameTheAppDoesNotHaveIsTheSameAsNoTable() {
        let wrong = Auth0Strings(bundle: Self.appBundle, table: "NoSuchTable", language: "fr")
        #expect(wrong(.mfa.errors.close) == "Close")
    }

    // MARK: - The default is the SDK's English

    @Test func nothingPassedIsTheSDKsEnglish() {
        #expect(Auth0Strings.default(.mfa.errors.close) == "Close")
        #expect(Auth0Strings()(.mfa.errors.startOver) == "Start over")
        #expect(Auth0Strings.default == Auth0Strings())
    }

    @Test func theMessagesDefaultsAreTheSDKsWordsReadInTheLanguageOfTheScreen() {
        let messages = MfaMessages.default
        #expect(Auth0Strings.default(messages.errors.close) == "Close")
        #expect(Self.french(messages.errors.close) == "Fermer (app)")
        #expect(messages.errors.network.title.description == "No connection.")
    }

    // MARK: - Placeholders, plurals, percent

    @Test func placeholdersAreFilledInFrench() {
        #expect(Self.french(Self.word("test.greeting", .init("Léa"), .init(3))) == "Bonjour Léa, il reste 3 essais")
    }

    @Test func positionalPlaceholdersLetFrenchReorder() {
        #expect(Self.french(Self.word("test.reordered", .init("A"), .init("B"))) == "B puis A")
    }

    @Test func aWordInsideAnotherIsReadInTheSameLanguage() {
        let inner = Auth0Text.mfa.errors.close
        #expect(Self.french(Self.word("test.nested", .init(inner))) == "« Fermer (app) »")
    }

    @Test func frenchPluralsComeFromFoundationWithFrenchRules() {
        // French reads 0 as singular, English doesn't: the rule is the language's, picked by Foundation.
        #expect(Self.french(Self.word("test.seconds", .init(0))) == "0 seconde")
        #expect(Self.french(Self.word("test.seconds", .init(1))) == "1 seconde")
        #expect(Self.french(Self.word("test.seconds", .init(5))) == "5 secondes")
        // The count is formatted with the language's grouping, so only the words around it are compared.
        #expect(Self.french(Self.word("test.seconds", .init(2_000_000))).hasSuffix("de secondes"))
    }

    @Test func englishPluralsOfTheSDK() {
        #expect(Auth0Strings.default(.signup.password.rules.minLength(1)) == "At least 1 character")
        #expect(Auth0Strings.default(.signup.password.rules.minLength(8)) == "At least 8 characters")
    }

    @Test func aPercentIsWrittenDoubledAndReadAsOne() {
        #expect(Self.french(Self.word("test.percent")) == "100 % sûr")
        #expect(Self.french(Self.word("test.percentArg", .init("Prêt"))) == "Prêt à 100 %")
    }

    @Test func theAppsOwnTextIsShownAsWrittenInEveryLanguage() {
        #expect(Self.french("Mes propres mots") == "Mes propres mots")
        #expect(Self.french(Auth0Text("50% off")) == "50% off")
    }

    // MARK: - Live switch, and no shared state

    @Test func changingTheValueChangesTheResolvedWord() {
        var strings = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "en")
        #expect(strings(.mfa.errors.close) == "Close")
        strings.language = "fr"
        #expect(strings(.mfa.errors.close) == "Fermer (app)")
        #expect(strings == Self.french)
    }

    @Test func twoValuesAtOnceKeepTheirOwnLanguage() {
        // Two embedded views in different languages: nothing is shared between them.
        let english = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "en")
        let word = Auth0Text.mfa.errors.close
        #expect(Self.french(word) == "Fermer (app)")
        #expect(english(word) == "Close")
        #expect(Self.french(word) == "Fermer (app)")
    }

    @Test func aStoredWordIsReadAgainInTheNewLanguage() {
        // A validation message kept in a view's state is a key, so it follows a language switch.
        var errors = LoginFieldErrors()
        errors.validation = .login.validation.email
        let shown = errors.shown(server: nil)
        #expect(shown?.key == "login.validation.email")
        #expect(Auth0Strings.default(shown) == "Please enter a valid email address.")
    }

    @Test func theEnvironmentCarriesTheValueAndDefaultsToEnglish() {
        var environment = EnvironmentValues()
        #expect(environment.auth0Strings == .default)
        environment.auth0Strings = Self.french
        #expect(environment.auth0Strings(.mfa.errors.close) == "Fermer (app)")
    }

    @Test func anAppsOwnWordsBeatEveryLanguage() {
        var messages = MfaMessages.default
        messages.errors.close = "Dismiss"
        #expect(Self.french(messages.errors.close) == "Dismiss")
    }

    // MARK: - Direction

    @Test func aForcedRightToLeftLanguageLaysOutRightToLeft() {
        let arabic = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "ar")
        #expect(arabic.layoutIsRightToLeft)
        #expect(arabic(.mfa.errors.close) == "إغلاق")
        #expect(!Self.french.layoutIsRightToLeft)
    }

    // MARK: - Errors carry words, not text

    @Test func anErrorsWordsAreReadInTheLanguageOfTheScreen() {
        let error: Error = Auth0EmbeddedAuthError.discoveryConnectionMissing
        #expect(Auth0Text.of(error)?.key == "login.error.noConnection")
        // An app that only has the `Error` still gets English words.
        #expect((error as? LocalizedError)?.errorDescription == Auth0Strings.default(.login.error.noConnection))
    }
}
