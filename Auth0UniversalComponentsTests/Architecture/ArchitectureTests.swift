import Foundation
import Testing

// swiftlint:disable line_length
// (Dense rule tables and regexes read better on one line; wrapping them hides the rule.)

/// The dependency rules of the MFA design, checked against the source files. If one fails, a layer has started to
/// know something it must not.
///
///     Login ──(its own contract)──▶ (nothing)        Login knows nothing about MFA.
///     MFA Core ───────────────▶ (nothing)        The Core knows no login, no Auth0, and no specific factor.
///     Factor ─────────────────▶ Core             A factor knows the Core, not login or Auth0.
///     Adapter ────────────────▶ all of them      The only code that knows both sides.
@Suite
struct ArchitectureTests {

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let sources = root.appendingPathComponent("Auth0UniversalComponents")

    /// Swift files under `folder` (relative to the package sources), minus `except`, with comments removed so a note
    /// that merely mentions a word doesn't trip a rule.
    private func code(in folder: String, except: Set<String> = []) throws -> [(file: String, text: String)] {
        let base = Self.sources.appendingPathComponent(folder)
        let urls = (FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? []
        return try urls.filter { $0.pathExtension == "swift" && !except.contains($0.lastPathComponent) }.map {
            ($0.lastPathComponent, Self.strippingComments(try String(contentsOf: $0, encoding: .utf8)))
        }
    }

    /// Every factor folder (`MFA/Factors/<Name>`), found on disk, so a factor added later is held to the same rules.
    private static var factorFolders: [String] {
        let base = sources.appendingPathComponent("MFA/Factors")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted().map { "MFA/Factors/\($0)" }
    }

    private static func strippingComments(_ source: String) -> String {
        var text = source.replacingOccurrences(of: "/\\*[\\s\\S]*?\\*/", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "//[^\\n]*", with: "", options: .regularExpression)
        return text
    }

    private func violations(in files: [(file: String, text: String)], matching pattern: String) throws -> [String] {
        let regex = try NSRegularExpression(pattern: pattern)
        return files.flatMap { file, text -> [String] in
            let range = NSRange(text.startIndex..., in: text)
            return regex.matches(in: text, range: range).compactMap { match in
                Range(match.range, in: text).map { "\(file): \(text[$0])" }
            }
        }
    }

    @Test func sourcesAreFound() throws {
        #expect(try code(in: "MFA/Core").count >= 5, "the architecture rules would pass vacuously if no files were read")
        #expect(try code(in: "EmbeddedLogin/Domain").count >= 4)
        #expect(try code(in: "MFA/Factors/Push").count >= 5)
        #expect(try code(in: "MFA/Factors/PhoneCode").count >= 7)
        #expect(try code(in: "MFA/Factors/EmailCode").count >= 5)
        #expect(try code(in: "MFA/Factors/Totp").count >= 7)
        #expect(Self.factorFolders.count >= 3, "\(Self.factorFolders)")
        #expect(try code(in: "EmbeddedLogin").count >= 10)
    }

    /// The SDK hands the credentials to the app and keeps nothing: no Keychain code and no Auth0 credentials manager
    /// anywhere in the login or the MFA. Where the credentials go is the app's decision.
    @Test func loginAndMfa_keepNoCredentials() throws {
        let sources = try code(in: "EmbeddedLogin") + code(in: "MFA")
        let found = try violations(in: sources, matching: #"\bCredentialsManager\b|SimpleKeychain|\bSecItem\w*|\.store\(credentials"#)
        #expect(found.isEmpty, "\(found)")
    }

    /// The passkey sign-in logic decides what to do with an offer and an answer; only the sheet (`Presentation/Passkey`)
    /// and the Auth0 client touch the system's passkey types. So the logic is tested without the system UI.
    @Test func passkeyLogic_knowsNothingOfTheSystemSheet() throws {
        // Sign-in's and sign-up's decisions alike: the sheet is behind `PasskeyAuthorizing`.
        let logic = try code(in: "EmbeddedLogin/Domain/Auth/Passkey") + code(in: "EmbeddedLogin/Domain/Coordination")
            + code(in: "EmbeddedLogin/Signup/Domain")
        #expect(logic.count >= 8, "the rule would pass vacuously if no files were read")
        let found = try violations(in: logic, matching:
            #"import AuthenticationServices|\bASAuthorization\w*|\bLoginPasskey\b|\bSignupPasskey\b"#)
        #expect(found.isEmpty, "\(found)")
    }

    @Test func login_knowsNothingAboutMfa() throws {
        // EmbeddedLoginView and EmbeddedSignupView are where the two are put together; everything else in the login is
        // blind to MFA.
        let login = try code(in: "EmbeddedLogin/Domain")
            + code(in: "EmbeddedLogin/Presentation", except: ["EmbeddedLoginView.swift", "EmbeddedSignupView.swift"])
        let found = try violations(in: login, matching: #"\bMfa\w*|\bMFA\b|\bPush[A-Z]\w*|Guardian"#)
        #expect(found.isEmpty, "\(found)")
    }

    @Test func signup_knowsNothingAboutMfa() throws {
        let signup = try code(in: "EmbeddedLogin/Signup")
        #expect(signup.count >= 8, "the rule would pass vacuously if the files weren't found")
        let found = try violations(in: signup, matching: #"\bMfa\w*|\bMFA\b|\bPush[A-Z]\w*|Guardian"#)
        #expect(found.isEmpty, "\(found)")
    }

    @Test func core_knowsNeitherLoginNorAuth0NorAnySpecificFactor() throws {
        let core = try code(in: "MFA/Core") + code(in: "MFA/Configuration")
            + code(in: "MFA/Presentation", except: ["MfaScreenKit.swift"])
        // No login, no Auth0 SDK types, no additional-step types.
        let found = try violations(in: core, matching: #"import Auth0\b|\bLogin[A-Z]\w*|\bEmbedded[A-Z]\w*|NextAction|AdditionalStep"#)
        #expect(found.isEmpty, "\(found)")
        // No factor by name: it would mean the Core has to change to add one.
        let factorNames = try violations(in: core, matching: #"(?i)\b(push|guardian|otp|totp|sms|phone|email|recovery|passkey|webauthn)\w*"#)
        #expect(factorNames.isEmpty, "\(factorNames)")
    }

    @Test func core_hasNoClosedListOfFactors() throws {
        let core = try code(in: "MFA/Core") + code(in: "MFA/Configuration") + code(in: "MFA/Presentation")
        let found = try violations(in: core, matching: #"enum\s+MfaFactor(Kind|Type)\b|case\s+\.?(otp|push|phone|email|recoveryCode)\b"#)
        #expect(found.isEmpty, "\(found)")
    }

    @Test func everyFactor_knowsTheCore_notLoginOrAuth0() throws {
        for folder in Self.factorFolders {
            let found = try violations(in: code(in: folder), matching: #"import Auth0\b|\bLogin[A-Z]\w*|\bEmbedded[A-Z]\w*|NextAction|AdditionalStep|EmbeddedAuth"#)
            #expect(found.isEmpty, "\(folder): \(found)")
        }
    }

    @Test func everyFactor_reachesTheServerOnlyThroughItsOwnTransportProtocol() throws {
        for folder in Self.factorFolders {
            let found = try violations(in: code(in: folder), matching: #"URLSession|URLRequest|\.authorize\(|challengePush\(|verifyOob\(|challengePhone\(|challengeEmail\(|verifyOtp\(|verifyRecoveryCode\(|confirmRecoveryCode\(|enrollPhone\(|enrollRecoveryCode\(|enrollTotp\(|confirmTotp\("#)
            #expect(found.isEmpty, "\(folder): \(found)")
        }
    }

    /// The email factor runs on the phone code engine as it is. One file says so; the rest of the folder speaks only of
    /// email, so renaming the engine later touches that file alone.
    @Test func emailCode_namesThePhoneCodeEngine_onlyInItsSeam() throws {
        let rest = try code(in: "MFA/Factors/EmailCode", except: ["EmailCodeEngine.swift"])
        let found = try violations(in: rest, matching: #"\bPhone[A-Z]\w*"#)
        #expect(found.isEmpty, "\(found)")
        let seam = try code(in: "MFA/Factors/EmailCode").filter { $0.file == "EmailCodeEngine.swift" }
        #expect(seam.count == 1, "the rule would pass vacuously if the seam were renamed")
    }

    /// Setting up a phone ends in the phone code step as it is. Two files say so, the engine and the sheet that shows
    /// its model; the rest of the folder speaks only of enrollment, so changing the engine later touches those two.
    @Test func phoneEnrollment_namesThePhoneCodeEngine_onlyInItsSeam() throws {
        let seamFiles: Set<String> = ["PhoneEnrollmentEngine.swift", "PhoneEnrollmentCodeSheet.swift"]
        let rest = try code(in: "MFA/Factors/PhoneEnrollment", except: seamFiles)
        #expect(rest.count >= 5, "the rule would pass vacuously if the folder were renamed")
        let found = try violations(in: rest, matching: #"\bPhoneCode\w*"#)
        #expect(found.isEmpty, "\(found)")
        let seam = try code(in: "MFA/Factors/PhoneEnrollment").filter { seamFiles.contains($0.file) }
        #expect(seam.count == 2, "the rule would pass vacuously if the seam were renamed")
    }

    /// The sheet is a piece of the design system: it takes any content and knows no flow, no factor and no Auth0, and
    /// holds no words (its caller passes them).
    @Test func bottomSheet_knowsNoFlowNoFactorNoAuth0_andHoldsNoWords() throws {
        // The previews' sample copy is the one place words appear, and it is compiled for previews only.
        let files = try code(in: "BottomSheet", except: ["Auth0BottomSheetPreviews.swift"])
        #expect(files.count >= 3, "the rule would pass vacuously if the folder were renamed")
        let found = try violations(in: files, matching: #"import Auth0\b|\bLogin[A-Z]\w*|\bEmbedded[A-Z]\w*|\bMfa[A-Z]\w*|\bSignup[A-Z]\w*|NextAction|AdditionalStep"#)
        #expect(found.isEmpty, "\(found)")
        let words = try violations(in: files, matching: #"\b(Text|Button|Label|TextField|SecureField|Toggle|Link|Section)\(\s*\""|\.accessibility(Label|Hint|Value)\(\s*\""|\.navigationTitle\(\s*\""|String\(localized|NSLocalizedString|LocalizedStringKey\(\s*\""#)
        #expect(words.isEmpty, "\(words)")
    }

    @Test func screenKit_isTheOnlyCorePresentationFileThatNamesSharedComponents() throws {
        let presentation = try code(in: "MFA/Presentation", except: ["MfaScreenKit.swift"])
        let found = try violations(in: presentation, matching: #"Guardian|BrandSpinner|LoginPrimaryButton|embeddedScreenChrome"#)
        #expect(found.isEmpty, "\(found)")
    }
}

// swiftlint:enable line_length
