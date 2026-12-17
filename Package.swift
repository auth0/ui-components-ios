// swift-tools-version:6.0

import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v5)
]

let package = Package(
    name: "Auth0UniversalComponents",
    // POC (option C): the SDK's words are English, in Resources/Localizable.xcstrings.
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14), .visionOS(.v1)],
    products: [.library(name: "Auth0UniversalComponents", targets: ["Auth0UniversalComponents"])],
    dependencies: [
        // Embedded Login needs the Flow 2 APIs (Guardian push, a password at sign-in and sign-up, PKCE). beta.6 is the
        // version the Cartfile pins and this SDK is built and tested against, so Swift Package Manager pins exactly it
        // too: the Embedded Auth API still changes between betas. Move it together with the Cartfile.
        .package(url: "https://github.com/auth0/Auth0.swift.git", exact: "4.0.0-beta.6")
    ],
    targets: [
        .target(
            name: "Auth0UniversalComponents",
            dependencies: [
                .product(name: "Auth0", package: "Auth0.swift")
            ],
            path: "Auth0UniversalComponents",
            exclude: ["Info.plist"],
            resources: [.copy("PrivacyInfo.xcprivacy"),
                        .process("Resources/Media/Media.xcassets"),
                        .process("Resources/Colors/Colors.xcassets"),
                        .copy("Resources/Fonts"),
                        // POC: the English words. Xcode compiles the catalog; Swift Package Manager copies it as it is.
                        .process("Resources/Localizable.xcstrings"),
                        // The phone field's country list; without it the picker is empty under SwiftPM.
                        .copy("Core/Utils/CountryCodePicker/CountryCodes.json")],
            swiftSettings: swiftSettings),
        .testTarget(
            name: "Auth0UniversalComponentsTests",
            dependencies: [
                "Auth0UniversalComponents",
                .product(name: "Auth0", package: "Auth0.swift")
            ],
            path: "Auth0UniversalComponentsTests",
            exclude: ["Info.plist", "Auth0.plist"],
            swiftSettings: swiftSettings)
    ]
)
