@testable import Auth0UniversalComponents
import Foundation
import SwiftUI
import Testing

/// POC (option C): the lookup order, the default, French placeholders and plurals, a live switch and `%`.
///
/// The app's table is a folder of `.strings` and `.stringsdict` files written to a temporary directory, so these
/// tests read the same files Xcode would produce, under Xcode and under `swift test`.
@Suite
struct Auth0StringsTests {

    /// An "app bundle" with a French table named `Test`, and an English one that has only some words.
    private static let appBundle: Bundle = {
        let name = "auth0-strings-\(UUID().uuidString).bundle"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let french = root.appendingPathComponent("fr.lproj")
        try? FileManager.default.createDirectory(at: french, withIntermediateDirectories: true)
        let strings = """
        "mfa.errors.close" = "Fermer (app)";
        "test.greeting" = "Bonjour %1$@, il reste %2$lld essais";
        "test.reordered" = "%2$@ puis %1$@";
        "mfa.errors.startOver" = "mfa.errors.startOver";
        "test.percent" = "100 %% sûr";
        "test.percentArg" = "%@ à 100 %%";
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
        return Bundle(path: root.path)!
    }()

    private static let french = Auth0Strings(bundle: appBundle, table: "Test", language: "fr")

    // MARK: - Lookup order

    @Test func theAppsTableInTheChosenLanguageWins() {
        #expect(Self.french("mfa.errors.close") == "Fermer (app)")
    }

    @Test func aWordTheAppLacksFallsToTheSDKsEnglish() {
        // The app's table has no `mfa.errors.tokenInvalid.title`; a forced language does not fall back by itself.
        #expect(Self.french("mfa.errors.tokenInvalid.title") == "Sign-in session ended.")
    }

    @Test func aTableEntryThatIsJustTheKeyIsNoWord() {
        // Xcode compiles the source language of a catalog with no words for it as `key = key`.
        #expect(Self.french("mfa.errors.startOver") == "Start over")
    }

    @Test func anUnknownKeyComesBackAsItself() {
        #expect(Self.french("nobody.defined.this") == "nobody.defined.this")
        #expect(Auth0Strings.default("nobody.defined.this") == "nobody.defined.this")
    }

    @Test func aLanguageTheAppHasNoColumnForFallsToTheSDKsEnglishNotToFrench() {
        let german = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "de")
        #expect(german("mfa.errors.close") == "Close")
        let english = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "en")
        #expect(english("mfa.errors.close") == "Close")
    }

    @Test func aRegionalLanguageUsesItsBaseLanguageColumn() {
        let canadian = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "fr-CA")
        #expect(canadian("mfa.errors.close") == "Fermer (app)")
        let underscore = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "fr_CA")
        #expect(underscore("mfa.errors.close") == "Fermer (app)")
    }

    @Test func aTableNameTheAppDoesNotHaveIsTheSameAsNoTable() {
        let wrong = Auth0Strings(bundle: Self.appBundle, table: "NoSuchTable", language: "fr")
        #expect(wrong("mfa.errors.close") == "Close")
    }

    // MARK: - The default is today's behaviour

    @Test func nothingPassedIsTheSDKsEnglish() {
        #expect(Auth0Strings.default("mfa.errors.close") == "Close")
        #expect(Auth0Strings()("mfa.errors.startOver") == "Start over")
        #expect(Auth0Strings.default == Auth0Strings())
    }

    @Test func theMessagesDefaultsAreEnglishWithoutAnApp() {
        #expect(MfaMessages.default.errors.close == "Close")
        #expect(MfaMessages.default.errors.network.title == "No connection.")
    }

    // MARK: - Placeholders, plurals, percent

    @Test func placeholdersAreFilledInFrench() {
        #expect(Self.french("test.greeting", "Léa", 3) == "Bonjour Léa, il reste 3 essais")
    }

    @Test func positionalPlaceholdersLetFrenchReorder() {
        #expect(Self.french("test.reordered", "A", "B") == "B puis A")
    }

    @Test func frenchPluralsUseOneManyAndOther() {
        #expect(Self.french.plural("test.seconds", count: 0) == "0 seconde")
        #expect(Self.french.plural("test.seconds", count: 1) == "1 seconde")
        #expect(Self.french.plural("test.seconds", count: 5) == "5 secondes")
        // The count is formatted with the language's grouping, so only the words around it are compared.
        #expect(Self.french.plural("test.seconds", count: 2_000_000).hasSuffix("de secondes"))
        #expect(Self.french.plural("test.seconds", count: 2_000_000).hasPrefix("2"))
    }

    @Test func aPercentIsWrittenDoubledAndReadAsOne() {
        #expect(Self.french("test.percent") == "100 % sûr")
        #expect(Self.french("test.percentArg", "Prêt") == "Prêt à 100 %")
    }

    @Test func aWordWithNoArgumentsIsNotFormatted() {
        // A stray `%` in a translator's text (no arguments passed) must not crash or garble the rest.
        #expect(Auth0Strings.default("nobody.defined.100%") == "nobody.defined.100%")
    }

    // MARK: - Live switch

    @Test func changingTheValueChangesTheResolvedWord() {
        var strings = Auth0Strings(bundle: Self.appBundle, table: "Test", language: "en")
        #expect(strings("mfa.errors.close") == "Close")
        strings.language = "fr"
        #expect(strings("mfa.errors.close") == "Fermer (app)")
        #expect(strings == Self.french)
    }

    @Test func theEnvironmentCarriesTheValueAndDefaultsToEnglish() {
        var environment = EnvironmentValues()
        #expect(environment.auth0Strings == .default)
        environment.auth0Strings = Self.french
        #expect(environment.auth0Strings("mfa.errors.close") == "Fermer (app)")
    }

    @Test func wordsReadOutsideAViewFollowTheCurrentValueWhenTheyAreRead() {
        // One `MfaMessages` value, made before the switch and read after it: it was not frozen at creation.
        let messages = MfaMessages.default
        #expect(messages.errors.close == "Close")
        Auth0Strings.$override.withValue(Self.french) {
            #expect(messages.errors.close == "Fermer (app)")
            #expect(MfaMessages.default.errors.close == "Fermer (app)")
        }
        #expect(messages.errors.close == "Close")
    }

    @Test func anAppsOwnWordsBeatEveryLanguage() {
        var messages = MfaMessages.default
        messages.errors.close = "Dismiss"
        Auth0Strings.$override.withValue(Self.french) {
            #expect(messages.errors.close == "Dismiss")
        }
    }
}
