![ui-components-ios](https://cdn.auth0.com/website/sdks/banners/ui-components-ios.png)

![Build Status](https://img.shields.io/github/actions/workflow/status/auth0/ui-components-ios/main.yml?style=flat)
[![Coverage Status](https://img.shields.io/codecov/c/github/auth0/ui-components-ios/master.svg?style=flat)](https://codecov.io/github/auth0/ui-components-ios)
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/auth0/ui-components-ios)
![License](https://img.shields.io/github/license/auth0/Auth0.swift.svg?style=flat)

📚 [Documentation](#documentation) • 🚀 [Getting Started](#getting-started) • 💻 [Sample App](#running-the-sample-app) • 📃 [**Support Policy**](#support-policy) • 💬 [**Feedback**](#feedback)

## Documentation

Composable UI building blocks for MFA enrollment and verification on iOS, built with SwiftUI Compose. This library provides ready-to-use components that integrate seamlessly with Auth0's authentication flows.
- [Sample App](https://github.com/auth0/ui-components-ios/tree/main/AppUIComponents)
- [Examples](https://github.com/auth0/ui-components-ios/blob/main/EXAMPLES.md) — initialisation, Embedded Login, multi-factor steps, and changing their words and screens
- [API Documentation](https://github.com/auth0/ui-components-ios/blob/main/Documentation.docc/Documentation.md)
- [Theme System](https://github.com/auth0/ui-components-ios/blob/main/Documentation.docc/ThemeSystem.md) — customise colours, typography, spacing, radii, and component sizes

## Features

This library provides ready-to-use UI components for multi-factor authentication:

- 🔐 **TOTP (Time-based One-Time Password)** - Authenticator app support with QR code enrollment, and its code as a step when signing in with Embedded Login
- 📱 **Push Notifications** - Secure push-based authentication
- 💬 **SMS OTP** - Phone number verification via one-time codes
- 📧 **Email OTP** - Email-based verification, and its code as a step when signing in with Embedded Login
- 🔑 **Recovery Codes** - Backup authentication codes for account recovery, enrolled in My Account and usable as a step when signing in with Embedded Login
- 🔓 **Embedded Login (beta)** - Native email or SMS one-time-code sign-in, or a password, or a passkey (opt-in, `passkey: .offered`), with `EmbeddedLoginView`, and sign-up with an email, a phone number, or both, and a password or a passkey (opt-in) when the connection collects one, with `EmbeddedSignupView`; the logo, layout and words of the entry screen follow your theme and can be replaced. Every embedded sign-in and sign-up uses PKCE, with nothing to configure. When the tenant asks for more, multi-factor steps run in place: Guardian push, the code from an authenticator app, SMS, voice and email codes, and recovery codes. See [Examples](EXAMPLES.md#embedded-login)
- 📱 **Set up a second step at sign-up** - When the tenant asks a new user for one, a text-message or voice-call code is set up in place, on bottom sheets, with nothing to configure. See [Examples](EXAMPLES.md#set-up-a-text-message-code-at-the-end-of-sign-up)
- 🔐 **Passkeys** - Passwordless authentication using FIDO2/WebAuthn standards: enroll a passkey in My Account, create one at Embedded sign-up, and sign in with it in Embedded Login (Requires iOS 17.0+, macOS 14.0+, visionOS 1.0+)
- ✨ **Skeleton shimmer loading** - Card screens show animated, theme-aware skeleton placeholders while data loads (light/dark mode, Reduce Motion aware)

All components are built on top of the [Auth0 Swift SDK](https://github.com/auth0/Auth0.swift) and integrate with Auth0's My Account APIs.

> ⚠️ **My Account APIs Required** - This SDK requires [My Account APIs](https://auth0.com/docs/manage-users/my-account-api) which are currently in early access. Please reach out to Auth0 support to enable My Account APIs for your tenant.

> ⚠️ **BETA RELEASE** - This SDK is currently in beta. APIs may change before the stable release.

## Getting Started

### Requirements

- iOS 17.0+
- macOS 14.0+
- visionOS 1.0+
- Swift 6.0+
- Xcode 26.0+

### Compatibility

| Universal Components | Auth0.swift | Notes |
|---|---|---|
| 1.0.0-beta.9 | 4.0.0-beta.6 (exact) | Breaking: needs **iOS 17 / macOS 14** (was iOS 16 / macOS 13), because Auth0.swift 4.0.0-beta.6 and its SimpleKeychain and JWTDecode.swift dependencies do. This applies to the whole package, My Account screens included. Carthage users rebuild every platform (see the [CHANGELOG](CHANGELOG.md)). Also breaking in behaviour, with no API change: a breached password and an Action's refusal stay on the sign-up's password screen, an Action's own message is shown, and too many resends is inline at sign-in |
| 1.0.0-beta.8 | 4.0.0-beta.5 (exact) | Adds sign-up with a passkey to Embedded Login (opt-in: `EmbeddedSignupView(passkey: .offered)`), and renames the first screen's username button to "Continue with Username". No breaking changes |
| 1.0.0-beta.7 | 4.0.0-beta.5 (exact) | Adds password sign-up and passkey sign-in (opt-in: `EmbeddedLoginView(passkey: .offered)`) to Embedded Login; embedded sign-in and sign-up use PKCE. Breaking: needs exactly Auth0.swift 4.0.0-beta.5 (see the [CHANGELOG](CHANGELOG.md)) |
| 1.0.0-beta.6 | 4.0.0-beta.3 (exact) | Adds sign-up with an email and a phone number, voice codes at sign-in, `onAccountCreated` and a restylable toast. Breaking: pins Auth0.swift 4.0.0-beta.3 exactly |
| 1.0.0-beta.5 | 4.0.0-beta.3+ (< 5.0.0) | Adds sign-up with an email or a phone number to Embedded Login, and a composable entry screen with a brand logo. No breaking changes |
| 1.0.0-beta.4 | 4.0.0-beta.3+ (< 5.0.0) | Adds password sign-in to Embedded Login, and email codes, the authenticator app's code and recovery codes as multi-factor steps. Breaking: needs Auth0.swift 4.0.0-beta.3 or later. A user whose only factor is an authenticator app now gets its code screen instead of `MfaError.noEligibleFactors` (see the [CHANGELOG](CHANGELOG.md)) |
| 1.0.0-beta.3 | 4.0.0-beta.1+ (< 5.0.0) | Adds sign-in with a phone number (SMS OTP) to Embedded Login, and SMS and voice codes as multi-factor steps. No breaking changes |
| 1.0.0-beta.2 | 4.0.0-beta.1+ (< 5.0.0) | Adds multi-factor authentication (Guardian push) to Embedded Login. Breaking: `EmbeddedLoginView` hands the credentials to `onAuthenticated` instead of storing them |
| 1.0.0-beta.1 | 4.0.0-beta.0+ (< 5.0.0) | Adds Embedded Login. Breaking: needs the Auth0.swift 4 beta |
| 1.0.0-beta.0 | 2.21.0+ (< 3.0.0) | First beta |

> ⚠️ **Auth0.swift is pinned.** Swift Package Manager uses exactly Auth0.swift `4.0.0-beta.6`, the version the Cartfile pins and this SDK is tested against, so a newer Auth0.swift pre-release can't change what it builds against. If your app also depends on Auth0.swift directly, use `4.0.0-beta.6` too. `1.0.0-beta.8` and `1.0.0-beta.7` pin `4.0.0-beta.5`, `1.0.0-beta.6` pins `4.0.0-beta.3`, and `1.0.0-beta.5` and earlier accepted any version from `4.0.0-beta.3` but don't build against `4.0.0-beta.4` or later.
>
> ⚠️ **iOS 17 / macOS 14 minimum.** Auth0.swift `4.0.0-beta.6` requires iOS 17 and macOS 14, so the SDK does too, from the first release that pins it. An app that targets iOS 16 or macOS 13 can stay on `1.0.0-beta.8` with Auth0.swift `4.0.0-beta.5`, or raise its deployment target; Swift Package Manager reports "requires minimum platform version 17.0" otherwise. Carthage reports no resolution error: an app that targets iOS 16 gets only a linker warning that the frameworks were built for a newer iOS, and must raise its target or stay on `1.0.0-beta.8`.

> ⚠️ **Breaking change in 1.0.0-beta.1:** This SDK now depends on the **pre-release Auth0.swift `4.0.0-beta.0`**, up from Auth0.swift 2.x. If your app also depends on Auth0.swift directly, move it to `4.0.0-beta.0` or later. If you aren't ready to move, pin this SDK with `exact: "1.0.0-beta.0"`. See the [CHANGELOG](CHANGELOG.md) for the migration notes.

### Installation

#### Swift Package Manager

Add the following to your `Package.swift`:

> **Note:** The range below also accepts later `1.0.0` betas, and the betas after `1.0.0-beta.8` need iOS 17 or later (Auth0.swift 4.0.0-beta.6 does). An app that still supports iOS 16 should stay on one beta, with `exact: "1.0.0-beta.8"`.

```swift
.package(url: "https://github.com/auth0/ui-components-ios.git", from: "1.0.0-beta.9")
```

Or use Xcode: File → Add Packages → Enter the repository URL.

#### Carthage

Add the following to your `Cartfile`:

```
github "auth0/ui-components-ios" "1.0.0-beta.9"
```

### Configure the SDK

#### Step 1: Configure Auth0 Credentials

You can configure the SDK in two ways:

#### Option A: Using Auth0.plist (Recommended)

1. Create `Auth0.plist` in your Xcode project:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Domain</key>
    <string>YOUR_AUTH0_DOMAIN.auth0.com</string>
    <key>ClientId</key>
    <string>YOUR_AUTH0_CLIENT_ID</string>
</dict>
</plist>
```

2. Ensure `Auth0.plist` is added to your target's Build Phases.

#### Option B: Programmatic Configuration

Pass your credentials directly during initialization.

### Step 2: Initialize Auth0Dependencies in Your App

Initialize `Auth0Dependencies` in your app's entry point. This **must be done before** using any UI components.

```swift
import SwiftUI
import Auth0UniversalComponents

// Custom token provider
struct YourTokenProvider: TokenProvider {
    func fetchAPICredentials(audience: String, scope: String) async throws -> APICredentials {
        // Your custom logic to retrieve access token
    }
}

@main
struct MyApp: App {
    init() {
        // Initialize with Auth0.plist
        Auth0UniversalComponentsSDKInitializer.initialize(tokenProvider: YourTokenProvider())
        // OR initialize programmatically
        //Auth0UniversalComponentsSDKInitializer.initialize(session: URLSession = .shared,
        //                                           bundle: Bundle = .main,
        //                                           domain: "your-auth0-domain",
        //                                           clientId: "your_client_id",
        //                                           audience: "https://your-auth0-domain.auth0.com/me/",
        //                                           tokenProvider: YourTokenProvider())
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                MyRootView()
                    .navigationDestination(for: AppRoute.self) { route in
                        // Your app's route handler
                    }
            }
        }
    }
}
```

### Step 3: Use UI Components

Once initialized, embed `MyAccountAuthMethodsView` inside your app's `NavigationStack`. Use `.embeddedInNavigationStack()` and inject your navigation path so the SDK can push its internal screens onto your stack:

```swift
import SwiftUI
import Auth0UniversalComponents

@main
struct MyApp: App {
    @StateObject private var router = Router<AppRoute>()

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $router.path) {
                MyRootView()
                    .navigationDestination(for: AppRoute.self) { route in
                        switch route {
                        case .authMethods:
                            MyAccountAuthMethodsView()
                                .embeddedInNavigationStack()
                        }
                    }
            }
            .environment(\.hostNavigationPath, $router.path)
            .environmentObject(router)
        }
    }
}
```

### Universal Login Step-Up Flow

This SDK uses **Universal Login** for step-up authentication flows. When an MFA-required error is encountered, the SDK automatically initiates a step-up flow to allow users to complete the required MFA challenge.

#### Prerequisites for Universal Login

To enable the step-up flow, configure the following in your Auth0 Tenant:

1. **Associated Domains** - Add your app's associated domain to your Auth0 application settings
2. **Callback URLs** - Configure the following in your Auth0 application:
   - Add your app's callback URL (e.g., `com.yourcompany.yourapp://YOUR_AUTH0_DOMAIN/ios/com.yourcompany.yourapp/callback`)
   - Ensure it matches your app's URL scheme and associated domain configuration

#### Configuration Steps

1. In your Xcode project, enable Associated Domains capability
2. Add your domain entitlement (e.g., `applinks:YOUR_AUTH0_DOMAIN.auth0.com`)
3. Configure your Auth0 application settings with the callback URL
4. The SDK will automatically handle the Universal Login flow when MFA is required

For more detailed information on Universal Login configuration, associated domains, and callback URL setup, refer to the [Auth0.swift SDK documentation](https://github.com/auth0/Auth0.swift/blob/master/README.md).

### Components

#### Authentication Methods
Display and manage user's authentication methods.

```swift
MyAccountAuthMethodsView()
```

Allows users to:
- View connected authenticators
- Enroll in new authentication methods (TOTP, Push, Email, SMS, Recovery Code)
- Remove authentication methods

While fetching data, the card screens display animated **skeleton placeholders**. The shimmer adapts to light/dark mode, follows the active `Auth0Theme`, and falls back to a static placeholder when **Reduce Motion** is enabled — no configuration required.

#### Screenshots

| Authentication Methods | Manage Auth Methods |
|:---:|:---:|
| ![Auth Methods](./Screenshots/screenshot1.png) | ![MFA Setup](./Screenshots/screenshot2.png) |
| View connected authenticators | Delete/Add MFA |

## Sample App

This repository includes a sample app (`AppUIComponents` target) that demonstrates how to use the Auth0 UI Components SDK. You can use the sample app to explore the SDK's features and test the MFA components.

### Running the Sample App

1. **Clone the repository:**
   ```bash
   git clone https://github.com/auth0/ui-components-ios.git
   cd ui-components-ios
   ```

2. **Install dependencies using Carthage:**
   ```bash
   carthage bootstrap --use-xcframeworks
   ```

#### Option 1: Automated Setup (Recommended)

Use the bootstrap script to automatically create all required Auth0 resources and configure the sample app.

**Prerequisites:**
- [Node.js 20+](https://nodejs.org/)
- [Auth0 CLI](https://github.com/auth0/auth0-cli)

1. **Login to Auth0 CLI** with the required scopes:
   ```bash
   auth0 login --scopes "create:client_grants,update:client_grants,delete:client_grants,create:connections,create:resource_servers,create:roles,create:users,read:client_keys,read:client_grants,read:clients,read:connections,read:resource_servers,read:roles,update:clients,update:connections,read:connection_profiles,create:connection_profiles,update:connection_profiles,create:user_attribute_profiles,update:user_attribute_profiles,read:user_attribute_profiles,update:resource_servers,update:roles,update:tenant_settings,update:prompts"
   auth0 tenants list  # verify your tenant shows Active
   ```

2. **Run the bootstrap script:**
   ```bash
   cd scripts
   npm install
   npm run auth0:bootstrap <your-tenant-domain>
   ```

   This will:
   - Create a Native application configured for the iOS sample app
   - Enable the My Account API and create a Client Grant with MFA scopes
   - Create a database connection and admin role
   - Configure tenant settings for MFA
   - Update `Auth0.plist` with the generated credentials

#### Option 2: Manual Setup

1. **Create a Native application** in your Auth0 tenant and note the Client ID and Domain.

2. **Configure Allowed Callback URLs** in your Auth0 Dashboard. Add:
   ```
  https://YOUR_AUTH0_DOMAIN/ios/YOUR_BUNDLE_IDENTIFIER/callback,
  YOUR_BUNDLE_IDENTIFIER://YOUR_AUTH0_DOMAIN/ios/YOUR_BUNDLE_IDENTIFIER/callback
   ```
   Replace `{scheme}` and `{domain}` with your values.

3. **Configure Auth0 credentials:**

   **Important:** The `Auth0.plist` file is required for the sample app to build and run. You need to create this file.

   - Create `AppUIComponents/Auth0.plist` in your Xcode project with your Auth0 tenant information:
     ```xml
     <?xml version="1.0" encoding="UTF-8"?>
     <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
     <plist version="1.0">
     <dict>
         <key>Domain</key>
         <string>YOUR_AUTH0_DOMAIN.auth0.com</string>
         <key>ClientId</key>
         <string>YOUR_AUTH0_CLIENT_ID</string>
         <key>Audience</key>
         <string>https://YOUR_AUTH0_DOMAIN.auth0.com/api/v2/</string>
     </dict>
     </plist>
     ```
   - Ensure the file is added to the `AppUIComponents` target in Build Phases

4. **Open the project in Xcode:**
   ```bash
   open Auth0UniversalComponents.xcodeproj
   ```

5. **Select the `AppUIComponents` target** from the scheme dropdown

6. **Build and run the app:**

   #### Running on iOS Simulator

   - Select any iOS simulator from the device dropdown (e.g., iPhone 15 Pro)
   - Press `Cmd + R` or click the Run button
   - The app will build and launch in the simulator

   #### Running on a Physical Device

   To run the sample app on a physical device, you need to:

   - **Apple Developer Account**: Your device must be registered in your Apple Developer account
   - **Update Bundle Identifier**:
     1. Select the `AppUIComponents` target in Xcode
     2. Go to the "Signing & Capabilities" tab
     3. Update the bundle identifier to match your provisioning profile (e.g., `com.yourcompany.AppUIComponents`)
   - **Code Signing**: Ensure your team is selected and provisioning profile is valid
   - **Connect your device** via USB and select it from the device dropdown
   - Press `Cmd + R` or click the Run button

   Note: Without a valid provisioning profile and registered device, you will encounter code signing errors when attempting to run on a physical device.

### Portions of this SDK may have AI-assisted or generated code.

## Support Policy

This Policy defines the extent of the support for Xcode, Swift, and platform (iOS, macOS, tvOS, and watchOS) versions in Auth0.swift.

### Xcode

The only supported versions of Xcode are those that can be currently used to submit apps to the App Store. Once a Xcode version becomes unsupported, dropping it from Auth0.swift **will not be considered a breaking change**, and will be done in a **minor** release.

### Swift

The minimum supported Swift minor version is the one released with the oldest-supported Xcode version. Once a Swift minor becomes unsupported, dropping it from Auth0.swift **will not be considered a breaking change**, and will be done in a **minor** release.

### Platforms

We support only the last four major versions of any platform, including the current major version.

Once a platform version becomes unsupported, dropping it from ui-components-ios **will not be considered a breaking change**, and will be done in a **minor** release. For example, iOS 14 will cease to be supported when iOS 18 gets released, and ui-components-ios will be able to drop it in a minor release.

In the case of macOS, the yearly named releases are considered a major platform version for the purposes of this Policy, regardless of the actual version numbers.

## Feedback

### Contributing

We appreciate feedback and contribution to this repo! Before you get started, please see the following:

- [Auth0's general contribution guidelines](https://github.com/auth0/open-source-template/blob/master/GENERAL-CONTRIBUTING.md)
- [Auth0's code of conduct guidelines](https://github.com/auth0/open-source-template/blob/master/CODE-OF-CONDUCT.md)
- [ui-components-ios's contribution guide](CONTRIBUTING.md)

### Raise an issue

To provide feedback or report a bug, please [raise an issue on our issue tracker](https://github.com/auth0/Auth0.swift/issues).

### Vulnerability reporting

Please do not report security vulnerabilities on the public GitHub issue tracker. The [Responsible Disclosure Program](https://auth0.com/responsible-disclosure-policy) details the procedure for disclosing security issues.

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="https://cdn.auth0.com/website/sdks/logos/auth0_light_mode.png" width="150">
    <source media="(prefers-color-scheme: dark)" srcset="https://cdn.auth0.com/website/sdks/logos/auth0_dark_mode.png" width="150">
    <img alt="Auth0 Logo" src="https://cdn.auth0.com/website/sdks/logos/auth0_light_mode.png" width="150">
  </picture>
</p>
<p align="center">Auth0 is an easy-to-implement, adaptable authentication and authorization platform. To learn more check out <a href="https://auth0.com/why-auth0">Why Auth0?</a></p>
<p align="center">
This project is licensed under the Apache License 2.0. See the <a href="./LICENSE">LICENSE</a> file for more info.<br>
Copyright 2025 Okta, Inc.<br>
Licensed under the Apache License, Version 2.0 (the "<a href="./LICENSE">License</a>");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at<br>
&nbsp;&nbsp;&nbsp;&nbsp;<a href="http://www.apache.org/licenses/LICENSE-2.0">http://www.apache.org/licenses/LICENSE-2.0</a><br>
Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the <a href="./LICENSE">License</a> for the specific language governing permissions and
limitations under the License.
</p>
