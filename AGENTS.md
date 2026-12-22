# AI Agent Guidelines for Auth0 Universal Components iOS SDK

This document provides context and guidelines for AI coding assistants working with the Auth0 Universal Components iOS SDK codebase.

## Project Overview

**Auth0 Universal Components iOS SDK** provides pre-built, customizable SwiftUI components for managing Multi-Factor Authentication (MFA) enrollment and verification. Built on top of [Auth0.swift](https://github.com/auth0/Auth0.swift) and Auth0's My Account APIs, this SDK simplifies implementing MFA flows across iOS 17+, macOS 14+, and visionOS 1.0+.

> ⚠️ **BETA RELEASE** - This SDK is currently in beta. APIs may change before the stable release.

### Supported Platforms

- **iOS**: 17.0+
- **macOS**: 14.0+
- **visionOS**: 1.0+
- **Swift**: 6.0+
- **Xcode**: 26.0+

## Repository Structure

```text
ui-components-ios/
├── Auth0UniversalComponents/                  # Main SDK Target
│   ├── AuthMethodsHome/                # List & manage MFA factors
│   │   ├── Domain/                     # GetAuthMethodsUseCase, GetFactorsUseCase
│   │   └── Presentation/               # MyAccountAuthMethodsView(Model)
│   ├── EmailSMSEnrollment/             # SMS & Email OTP enrollment
│   │   ├── Domain/                     # Start/Confirm enrollment UseCases
│   │   └── Presentation/               # EmailPhoneEnrollmentView(Model)
│   ├── TOTPPushEnrollment/             # TOTP & Push enrollment
│   │   ├── Domain/                     # Start/Confirm TOTP/Push UseCases
│   │   └── Presentation/               # TOTPPushQRCodeView, OTPView
│   ├── RecoveryCode/                   # Recovery code generation
│   │   ├── Domain/                     # Start/Confirm recovery code UseCases
│   │   └── Presentation/               # RecoveryCodeEnrollmentView(Model)
│   ├── SaveAuthenticators/             # Manage saved factors
│   │   ├── Domain/                     # DeleteAuthMethodUseCase
│   │   └── Presentation/               # SavedAuthenticatorsScreen(ViewModel)
│   ├── EmbeddedLogin/                  # Native Email or SMS OTP, or username and password, sign-in and sign-up (email, phone, or both on one form); hands over to MFA when the tenant asks for more
│   │   ├── Domain/                     # LoginFlowCoordinator, AdditionalStep contract (no MFA types)
│   │   ├── Signup/                     # Email, phone, or both on one form (`SignupFormScreen`), then a password when the connection collects one (`SignupPasswordScreen`): coordinator, interactor, host view and its screens (no MFA types)
│   │   ├── Mfa/                        # Adapter: EmbeddedMfaStep + one binding per factor (knows both sides)
│   │   └── Presentation/               # EmbeddedLoginView, login screens, Entry/ (composable first screen), shared factor-screen pieces
│   ├── MFA/                            # Multi-factor engine (no login, no Auth0, no factor names)
│   │   ├── Core/                       # MfaFlowReducer, MfaController, MfaStep, MfaError, factor contract
│   │   ├── Configuration/              # MfaConfiguration, MfaMessages, MfaScreens, .onMfaError
│   │   ├── Presentation/               # MfaHostView and the standard screens
│   │   ├── Factors/PhoneEnrollment/    # Sets a phone up for texted codes (sign-up): number step, then the phone code step as it is (one seam file), sheets for both, transport protocol
│   │   ├── Factors/Push/               # Guardian push: state machine, session, model, screen, transport protocol
│   │   ├── Factors/PhoneCode/          # Texted or spoken code (one factor per delivery): state machine, session, model, screen, transport protocol
│   │   ├── Factors/RecoveryCode/       # Recovery code: check it, then save the new one: state machine, session, model, screen, transport protocol
│   │   ├── Factors/EmailCode/          # Emailed code: its own model, words and screen over the PhoneCode engine (one seam file, `EmailCodeEngine.swift`)
│   │   └── Factors/Totp/               # Authenticator app code: state machine, session, model, screen, transport protocol (nothing is sent first)
│   ├── BottomSheet/                    # The one bottom sheet (`Auth0BottomSheet`, `.auth0BottomSheet`): fits its content, rules in `BottomSheetBehavior`; knows no flow, factor or Auth0, and holds no words
│   ├── Toast/                          # The one toast (`Auth0ToastView`, `.auth0Toast`, `Auth0ToastStyle`), used by Embedded flows and My Account: behaviour rules, presenter (timing, announcement, dismissal), modifier
│   ├── Core/Utils/                     # Shared utilities
│   │   ├── OTPTextField.swift          # OTP code input component
│   │   ├── CountryCodePicker/          # Phone number country selection
│   │   └── Error/                      # ErrorScreen & ViewModel
│   ├── TokenProvider.swift             # Token management protocol
│   └── Auth0UniversalComponentsSDKInitializer.swift  # SDK setup
├── Auth0UniversalComponentsTests/             # Unit Tests
├── AppUIComponents/                    # Sample App
├── Package.swift                       # Swift Package Manager
├── Auth0UniversalComponents.xcodeproj         # Xcode Project
├── Cartfile                            # Carthage dependencies
└── README.md                           # Public documentation
```

## Architecture Overview

### Clean Architecture Layers

1. **Presentation Layer**
   - **Views**: SwiftUI Views for MFA enrollment/management
   - **ViewModels**: State management and presentation logic
   - **Coordinators**: Navigation and flow management (via NavigationStore)
   - **Responsibility**: User interface and user interaction

2. **Domain Layer**
   - **Entities**: Auth methods, factors, enrollment challenges
   - **UseCases**: MFA enrollment/verification business logic
   - **Protocols**: Abstractions for Auth0 API interactions
   - **Responsibility**: Business rules independent of UI or Auth0 implementation details

### MVVM Pattern

```
View ←→ ViewModel ←→ UseCase ←→ Auth0 API
  ↓         ↓          ↓
State   Published   Protocol
        Properties  Abstraction
```

- **View**: Observes ViewModel state, renders UI
- **ViewModel**: Transforms domain data into view state, handles user actions
- **UseCase**: Encapsulates Auth0 API calls and business logic
- **No direct View ↔ Domain communication**

## Auth0 Integration

### Dependencies

This SDK depends on:
- **[Auth0.swift](https://github.com/auth0/Auth0.swift)** - Core Auth0 authentication. Pinned **exactly** (now `4.0.0-beta.6`, which needs iOS 17 / macOS 14) in `Package.swift`, `Cartfile` and `Cartfile.resolved` (which also lists the exact SimpleKeychain and JWTDecode.swift versions that release requires): the Embedded Auth API still changes between betas, so the three move together and Carthage is rebuilt on every platform.
- **SimpleKeychain** - Secure credential storage
- **JWTDecode.swift** - JWT token parsing

### TokenProvider Protocol

All API calls require implementing the `TokenProvider` protocol:

```swift
protocol TokenProvider {
    func fetchAPICredentials(audience: String, scope: String) async throws -> APICredentials
}
```

This abstraction allows you to manage token retrieval (from CredentialsManager, cache, etc.) separately from UI components.

### SDK Initialization

**Required** before using any UI components:

```swift
import Auth0UniversalComponents

@main
struct MyApp: App {
    init() {
        Auth0UniversalComponentsSDKInitializer.initialize(
            tokenProvider: YourTokenProvider()
        )
        // OR with explicit configuration:
        // Auth0UniversalComponentsSDKInitializer.initialize(
        //     domain: "your-tenant.auth0.com",
        //     clientId: "your-client-id",
        //     audience: "https://your-tenant.auth0.com/me/",
        //     tokenProvider: YourTokenProvider()
        // )
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

### Universal Login & Step-Up Authentication

This SDK uses **Universal Login** for MFA step-up flows. When an MFA-required error is encountered, the SDK automatically initiates Universal Login.

**Prerequisites:**
1. **Associated Domains** capability in Xcode
2. **Callback URLs** configured in Auth0 dashboard
3. **URL Scheme** matching your bundle identifier

See [Auth0.swift documentation](https://github.com/auth0/Auth0.swift) for detailed setup.

## MyAccount API Client — Required Pattern

**All My Account API calls MUST use `MyAccountClientFactory.create()` instead of calling `Auth0.myAccount()` directly.**

This factory attaches the `Auth0-Client` HTTP header that identifies requests as originating from the UI Components SDK. The library name and version are defined centrally in `Auth0UniversalComponents/Version.swift`:

```swift
// Version.swift
let version = "1.0.0"
let libraryName = "universal-components-ios"
```

Embedded Login and sign-up clients come from `EmbeddedAuthFactory.create(...)` (`Core/Telemetry`), never from `Auth0.embeddedAuth(...)` directly, for the same header.

### Correct Usage

```swift
// In any UseCase
let client = MyAccountClientFactory.create(
    token: apiCredentials.accessToken,
    domain: dependencies.domain,
    session: session
)
let result = try await client.authenticationMethods.enrollTOTP().start()
```

### Incorrect Usage (will trigger SwiftLint error)

```swift
// DO NOT use Auth0.myAccount() directly — this bypasses telemetry headers
let client = Auth0.myAccount(token: token, domain: domain, session: session)
```

---

## MFA in Embedded Login: Layering Rules

Embedded Login (email or SMS code, or a password) and MFA are separate layers. `ArchitectureTests` reads the source and fails the build if a layer starts to know what it must not:

| Layer | May know | Must not know |
|---|---|---|
| Login (`EmbeddedLogin/Domain`, `Presentation`) | Its own `AdditionalStep` contract, Auth0.swift | Any MFA type, any factor |
| MFA engine (`MFA/Core`, `Configuration`, `Presentation`) | Itself, SwiftUI | The login, Auth0.swift, any factor by name |
| A factor (`MFA/Factors/<Name>`) | The engine's contract | The login, Auth0.swift, how requests are sent (it uses its own transport protocol) |
| Adapter (`EmbeddedLogin/Mfa`) | Everything above | — |

- **Screens only render the current step.** Decisions live in pure state machines (`MfaFlowReducer`, `PushApprovalMachine`, `PhoneCodeMachine`, `RecoveryCodeMachine`, `TotpMachine`); a screen renders a model and calls its actions.
- **One request at a time per sign-in, across factors.** Every factor's Embedded Login transport goes through the sign-in's shared `EmbeddedRequestGate`.
- **Adding a factor never edits the engine or the login:** an id, a model, a session, a transport protocol, words (`MfaFactorMessages` + an extension on `MfaMessages`), a screen, and a binding listed in `EmbeddedMfaStep`. `AddingAFactorTests` shows the shape.
- **Credentials are staged, then handed to the app once by the engine** (`EmbeddedMfaStager`). The SDK stores nothing: neither a factor nor the login touches the Keychain or `CredentialsManager`, and `ArchitectureTests` fails the build if one does. The app's `onAuthenticated(credentials)` closure decides where they go; if it throws, the sign-in ends as `credentialsNotSaved`.
- **Public API is the app's contract:** `MfaConfiguration`, `MfaStep`, `MfaError`, the standard screens and `.onMfaError`. The factor contract is internal.
- **A factor that sets something up** (`isEnrollment`) is listed even when the menu has one row, under the list's
  `enroll` header, so the user sees what is being set up before anything is asked. It can ask to be shown on a sheet
  (`presentation == .sheet`): the Core keeps the list behind it, locks the sheet while the factor `isBusy`, and
  dismissing goes back to the list. A factor can ask for the taller sheet for a step with more to read
  (`wantsTallSheet`, which becomes `MfaFactorStep.isTall`); the recovery code to save is one, and it is also locked
  (`isBusy`) for as long as it is up, so a swipe never leaves the code unsaved. The Core knows neither what is being
  set up nor what a sheet holds.
- **Enrollment is the server's call and belongs to sign-up.** There is no setting for it: the sign-up always says what
  it can run, and the server offers a set-up only when the tenant's policy asks a new user for a second step.
  `EmbeddedMfaStep.enrollmentBindings` is the one place that lists them; the sign-in's own step never gets them. The sign-up knows only the `AdditionalStep` contract: when
  the confirmation is answered with more to do and something runs it, `Auth0SignupInteractor` throws
  `SignupAdditionalStepRequired` and the coordinator hands over, with the credentials delivered through
  `AccountCreatingDelivery` so the app is told an account was created.
- Use "additional step" for what the login hands over, and "eligible factors" for what the user can choose from. Don't call MFA the "second" step or factor.

### Loading Indicators

On the Embedded Login and MFA screens (`EmbeddedLogin/Presentation`, `MFA/Presentation` and `MFA/Factors/*/Screens`), when
the user triggers a request (Continue, Verify, Send, Resend), show progress **on the button that triggered it**, and keep
the screen as it is. This is the same everywhere in the flow, so no screen feels different from the next. It doesn't apply
to the My Account screens (their ViewModel pattern is described under "Development Guidelines" and in the examples at
the end).

- Use the button's loader: `LoginPrimaryButton(_, isLoading:)` (`MfaPrimaryButton` in MFA screens). The shared
  `CodeEntryForm(isVerifying:)` already does this, and also locks the digit boxes.
- A text action that sends a request (e.g. "Continue without password") is a `LoginTextActionButton(isLoading:)`.
- A screen with several actions records which one was tapped, so only that one spins.
- Lock what the request makes meaningless (inputs, the other actions on the screen) instead of hiding it. A field
  locked by a request ignores input (`ignoresInput`) instead of being disabled, so it keeps the focus.
- Don't replace a screen's content with a full-screen or centered spinner, and don't add a "verifying" body or view for
  an action. A new factor's code screen is `CodeEntryForm` with `isVerifying` bound to the model.
- Existing exceptions are not action loaders and stay as they are: the Core's `MfaLoadingScreen` (a step with nothing
  to show yet) and the push waiting screen (a waiting state the design specifies).

## Key Technical Decisions

### UI Framework Support

- **Primary**: SwiftUI only (iOS 17+, macOS 14+, visionOS 1+)
- **No UIKit support** - Pure SwiftUI implementation
- **Availability**: Use `#available` checks for platform-specific features

### Concurrency Model

- **Primary**: Swift Concurrency (`async`/`await`)
- **State Management**: `@Published`, `@StateObject`, `@ObservableObject`
- **Threading**: `@MainActor` for UI updates and ViewModels

### Dependency Injection

- **Protocol-based DI**: ViewModels and UseCases depend on protocol abstractions
- **Constructor Injection**: Dependencies passed via initializers
- **Example**:
  ```swift
  protocol StartTOTPEnrollmentUseCase {
      func execute() async throws -> TOTPEnrollmentChallenge
  }

  @MainActor
  class TOTPPushQRCodeViewModel: ObservableObject {
      private let startTOTPUseCase: StartTOTPEnrollmentUseCase

      init(startTOTPUseCase: StartTOTPEnrollmentUseCase) {
          self.startTOTPUseCase = startTOTPUseCase
      }
  }
  ```

### Theming & Styling

- **Design tokens, no literals** (Embedded Login and sign-up; the My Account screens still have some): Read colours, fonts, spacing, radii, sizes and the brand logo from `@Environment(\.auth0Theme)`
  (`theme.colors…`, `theme.typography…`, `theme.spacing…`, `theme.radius…`, `theme.sizes…`, `theme.brand…`). Don't write a
  `Color` literal, a `.font(.system(size:))` or a bare point value in a view; if no token fits, add one (a new
  requirement gets a default in the protocol extension, so existing custom themes keep compiling).
- **Native SwiftUI styling**: Use built-in SwiftUI modifiers
- **Dynamic Type**: Support for accessibility text sizes
- **Dark Mode**: Full support for appearance switching
- **Platform-aware**: Adapts to iOS, macOS, and visionOS design patterns

### Words and languages (Embedded Login, sign-up, MFA, toast)

- **No word is written in a view.** Every user-facing word is a key in `Auth0UniversalComponents/Resources/Localizable.xcstrings` (English, with a translator comment that says where it appears), read in `body` with `@Environment(\.auth0Strings) private var strings` and `strings(.login.code.title)`. Previews are the exception.
- **Add a word:** add it to the catalog, then run `python3 scripts/generate-string-keys.py` to regenerate `Strings/Auth0Text+Keys.swift` (never edit it by hand). `StringCatalogTests` fails when the two differ, when a key is unused, or when a sample-app language misses a key, a placeholder or a plural form. Add the word to the sample's `AppUIComponents/UniversalComponents.xcstrings` too (fr, es, de, ar).
- **Store words as `Auth0Text`, not resolved `String`s**, in state, errors and models, so they follow a language switch. Resolve them only in `body`. A public text parameter takes `any Auth0TextConvertible`.
- One key per sentence, with positional placeholders (`%1$@`) so a language can reorder them. Plurals are plural entries. Don't change case in code (`lowercased()`).
- Layouts wrap by default; a line limit needs a reason (see `Internationalisation.md`). Use leading/trailing, never left/right; directional symbols use `.backward`/`.forward`. Codes and phone numbers are forced left to right.
- The SDK keeps no global language state: two views can use two languages.

## Development Guidelines

### Code Style

- **Language**: Swift 6.0+
- **Formatting**: SwiftLint + SwiftFormat rules (if configured)
- **Documentation**: DocC-style documentation (`///`) for public APIs
- **Naming Conventions**:
  - ViewModels: `[Component]ViewModel`
  - Views: `[Component]View` or `[Component]Screen`
  - UseCases: `[Action][Entity]UseCase` (e.g., `StartTOTPEnrollmentUseCase`)

### Component Design Principles

1. **Single Responsibility**: Each component handles one MFA factor type
2. **Composability**: Components can be nested and combined
3. **Accessibility**: Full VoiceOver and Dynamic Type support
4. **Security**: Secure handling of OTP codes, tokens, and recovery codes
5. **Cross-Platform**: Works seamlessly on iOS, macOS, and visionOS

### ViewModel Guidelines

```swift
@MainActor
final class EmailPhoneEnrollmentViewModel: ObservableObject {
    // MARK: - Published State
    @Published private(set) var state: EnrollmentState = .idle
    @Published var phoneNumber: String = ""
    @Published var selectedCountryCode: CountryCode = .default

    // MARK: - Dependencies
    private let startPhoneUseCase: StartPhoneEnrollmentUseCase
    private let confirmPhoneUseCase: ConfirmPhoneEnrollmentUseCase

    // MARK: - Initialization
    init(startPhoneUseCase: StartPhoneEnrollmentUseCase,
         confirmPhoneUseCase: ConfirmPhoneEnrollmentUseCase) {
        self.startPhoneUseCase = startPhoneUseCase
        self.confirmPhoneUseCase = confirmPhoneUseCase
    }

    // MARK: - Public Methods
    func startEnrollment() async {
        state = .loading
        do {
            let fullPhoneNumber = selectedCountryCode.dialCode + phoneNumber
            try await startPhoneUseCase.execute(phoneNumber: fullPhoneNumber)
            state = .otpSent
        } catch {
            state = .error(Auth0UIComponentError.from(error))
        }
    }

    func confirmEnrollment(otpCode: String) async {
        state = .confirming
        do {
            try await confirmPhoneUseCase.execute(otpCode: otpCode)
            state = .completed
        } catch {
            state = .error(Auth0UIComponentError.from(error))
        }
    }
}

// MARK: - Enrollment State
extension EmailPhoneEnrollmentViewModel {
    enum EnrollmentState: Equatable {
        case idle
        case loading
        case otpSent
        case confirming
        case completed
        case error(Auth0UIComponentError)

        static func == (lhs: EnrollmentState, rhs: EnrollmentState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.loading, .loading),
                 (.otpSent, .otpSent), (.confirming, .confirming),
                 (.completed, .completed):
                return true
            case (.error, .error):
                return true
            default:
                return false
            }
        }
    }
}
```

### View Guidelines

```swift
struct EmailPhoneEnrollmentView: View {
    @StateObject private var viewModel: EmailPhoneEnrollmentViewModel

    init(viewModel: @autoclosure @escaping () -> EmailPhoneEnrollmentViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        content
            .navigationTitle("Phone Verification")
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            phoneNumberInput
        case .otpSent, .confirming:
            otpInput
        case .completed:
            completionView
        case .error(let error):
            ErrorScreen(error: error, retry: { await viewModel.startEnrollment() })
        }
    }

    private var phoneNumberInput: some View {
        VStack {
            CountryPickerView(selectedCountry: $viewModel.selectedCountryCode)
            TextField("Phone Number", text: $viewModel.phoneNumber)
                .keyboardType(.phonePad)

            Button("Send Code") {
                Task {
                    await viewModel.startEnrollment()
                }
            }
            .disabled(viewModel.phoneNumber.isEmpty)
        }
        .padding()
    }

    private var otpInput: some View {
        VStack {
            Text("Enter the code sent to your phone")
            OTPTextField { otpCode in
                Task {
                    await viewModel.confirmEnrollment(otpCode: otpCode)
                }
            }
        }
    }

    private var completionView: some View {
        VStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.system(size: 60))
            Text("Phone verification successful!")
        }
    }
}
```

### Testing Requirements

- **Unit Tests**: XCTest for ViewModels and UseCases
- **Mock Dependencies**: Protocol-based mocks for TokenProvider and UseCases
- **Coverage Goals**: 80%+ for business logic
- **Security Testing**: Verify sensitive data handling
- **Anything that retries**: test it against `SessionAwareEmbeddedAuthClient`, which ends the sign-in on every failure but a continuation, a network error or the SDK's own input check (`invalidInput`, nothing was sent), as the SDK does. The plain `StubEmbeddedAuthClient` can't lose its session, so a retry that would hit a dead one passes against it.

```swift
@MainActor
final class EmailPhoneEnrollmentViewModelTests: XCTestCase {
    var sut: EmailPhoneEnrollmentViewModel!
    var mockStartUseCase: MockStartPhoneEnrollmentUseCase!
    var mockConfirmUseCase: MockConfirmPhoneEnrollmentUseCase!

    override func setUp() {
        super.setUp()
        mockStartUseCase = MockStartPhoneEnrollmentUseCase()
        mockConfirmUseCase = MockConfirmPhoneEnrollmentUseCase()
        sut = EmailPhoneEnrollmentViewModel(
            startPhoneUseCase: mockStartUseCase,
            confirmPhoneUseCase: mockConfirmUseCase
        )
    }

    func testStartEnrollmentSuccess() async {
        // Given
        mockStartUseCase.result = .success(())
        sut.phoneNumber = "1234567890"

        // When
        await sut.startEnrollment()

        // Then
        XCTAssertEqual(sut.state, .otpSent)
        XCTAssertEqual(mockStartUseCase.capturedPhoneNumber, "+11234567890")
    }

    func testStartEnrollmentFailure() async {
        // Given
        mockStartUseCase.result = .failure(Auth0UIComponentError.networkError)
        sut.phoneNumber = "1234567890"

        // When
        await sut.startEnrollment()

        // Then
        XCTAssertEqual(sut.state, .error(.networkError))
    }

    func testConfirmEnrollmentSuccess() async {
        // Given
        mockConfirmUseCase.result = .success(())
        sut.state = .otpSent

        // When
        await sut.confirmEnrollment(otpCode: "123456")

        // Then
        XCTAssertEqual(sut.state, .completed)
    }
}
```

## Build & Testing Commands

```bash
# Install Carthage dependencies (required for development)
carthage bootstrap --use-xcframeworks

# Build with Xcode
xcodebuild -project Auth0UniversalComponents.xcodeproj -scheme Auth0UniversalComponents build

# Run Tests
xcodebuild test -project Auth0UniversalComponents.xcodeproj -scheme Auth0UniversalComponents

# Or use Swift Package Manager
swift build
swift test

# Generate Documentation (if configured)
swift package generate-documentation

# Run SwiftLint (if configured)
swiftlint lint

# Run SwiftFormat (if configured)
swiftformat .
```

## MFA Components

### Available Enrollment Flows

1. **MyAccountAuthMethodsView** - Main entry point
   - Lists all enrolled factors
   - Navigate to enrollment screens
   - Delete existing factors
   - **ViewModels**: `MyAccountAuthMethodsViewModel`, `MyAccountAuthMethodViewModel`
   - **UseCases**: `GetAuthMethodsUseCase`, `GetFactorsUseCase`

2. **TOTPPushQRCodeView** - TOTP/Push enrollment
   - Display QR code for authenticator apps
   - Handle push notification setup
   - OTP verification
   - **ViewModels**: `TOTPPushQRCodeViewModel`, `OTPViewModel`
   - **UseCases**: `StartTOTPEnrollmentUseCase`, `ConfirmTOTPEnrollmentUseCase`, `StartPushEnrollmentUseCase`, `ConfirmPushEnrollmentUseCase`

3. **EmailPhoneEnrollmentView** - SMS/Email OTP
   - Country code picker for phone numbers
   - Email/phone input
   - OTP code verification
   - **ViewModel**: `EmailPhoneEnrollmentViewModel`
   - **UseCases**: `StartEmailEnrollmentUseCase`, `ConfirmEmailEnrollmentUseCase`, `StartPhoneEnrollmentUseCase`, `ConfirmPhoneEnrollmentUseCase`

4. **RecoveryCodeEnrollmentView** - Backup codes
   - Generate recovery codes
   - Display for user to save
   - Confirm enrollment
   - **ViewModel**: `RecoveryCodeEnrollmentViewModel`
   - **UseCases**: `StartRecoveryCodeEnrollmentUseCase`, `ConfirmRecoveryCodeEnrollmentUseCase`

5. **SavedAuthenticatorsScreen** - Factor management
   - View all enrolled factors
   - Delete factors
   - **ViewModel**: `SavedAuthenticatorsScreenViewModel`
   - **UseCases**: `DeleteAuthMethodUseCase`

### Core Utilities

Reusable components in `Core/Utils/`:
- **OTPTextField** - Multi-digit OTP input with auto-focus
- **CountryPickerView** - Country code selection for SMS
- **ErrorScreen** - Standardized error display with retry
- **NavigationStore** - Navigation state management
- **Auth0UIComponentError** - Unified error types

### Bottom sheet

There is one bottom sheet: `Auth0BottomSheet` (the inside) and `.auth0BottomSheet(isPresented:isDismissLocked:size:onDismiss:content:)` (the presentation) in `BottomSheet/`. It is internal. Don't write a second one.

**Put one together** by choosing the initializer that has the parts you need, and presenting it:

```swift
.auth0BottomSheet(isPresented: $isOpen, isDismissLocked: isSending, size: .half) {
    // A form: close button and heading pinned at the top, content that scrolls, a button pinned at the bottom.
    Auth0BottomSheet(title: Text(words.title), subtitle: Text(words.subtitle), closeLabel: Text(words.close),
                     onClose: { isOpen = false }) {
        phoneField
    } footer: {
        LoginPrimaryButton(words.send, isLoading: isSending) { send() }
    }
}

.auth0BottomSheet(isPresented: $isOpen) {
    // A list of choices: no close button (swiping down dismisses it), no footer.
    Auth0BottomSheet(title: Text(words.title)) {
        Auth0BottomSheetOptions(rows)      // [Auth0BottomSheetOption]: icon, title, subtitle, isEnabled, action
    }
}
```

- **Parts are optional:** the close button (use the `closeLabel:` initializers), the footer (leave `footer:` out, and no band is added), the title and subtitle (`title:` can be left out in the no-close initializers). `Auth0BottomSheetOptions` draws the rows and a divider between them; a row that can't be used right now is `isEnabled: false`, so its icon and title are dimmed and its line under them stays readable.
- **Size:** `size: .adaptive` (the default) is as tall as the content (`BottomSheetBehavior.layout`), takes the full height when the content needs more, grows to the full height while a field in the sheet has the keyboard (one probe in the modifier reads the keyboard and hands it down as `auth0BottomSheetIsKeyboardUp`), and the user can drag it to the largest height. `size: .half` is half the screen and `size: .tall` about two thirds (`BottomSheetBehavior.tallFraction`), and both stay there: the content scrolls inside, the keyboard doesn't grow them, and there is no larger height. Use `.half` for a short step that keeps the screen behind it in view (a phone number, a code) and `.tall` for a step with more to read (a recovery code to save). At an accessibility text size a fixed sheet is as tall as its content instead (`BottomSheetBehavior.effectiveSize`), as the text doesn't fit a fixed height. A flow can change the size while the sheet is up. The sheet is measured against the window, so it can be attached to any view. On macOS and visionOS the system shows its standard window: an adaptive sheet at the measured height, a fixed one at the height the window gives it (at least `sizes.bottomSheetMinHeight`).
- **Large text:** at an accessibility text size only the close button stays pinned. The title and subtitle scroll with the content (`BottomSheetBehavior.headingScrollsWithContent`) and the footer follows the content inside the scroll (`footerFollowsContent`), so pinned text can't leave the content no height. Everything inside the scroll is measured as one part, so an adaptive sheet's height is right in both layouts.
- **The footer and the keyboard:** a fixed sheet keeps its height, so while a field in it has the keyboard (and the keyboard is tall enough to cover the footer, not just an iPad shortcut bar) the footer sits right under the content, inside the scrolling area, and returns to the bottom when the keyboard goes (`BottomSheetBehavior.footerFollowsContent`). Its view is replaced when it moves, so a footer holds no text field and nothing with state of its own. An adaptive sheet grows instead, and its footer stays pinned.
- **The content must be an `Auth0BottomSheet`:** it reports its height, and an adaptive sheet stays hidden until that arrives, so no one sees it resize.
- **It holds no words and knows no flow, factor or Auth0.** The caller passes every piece of text as `Text`. `ArchitectureTests` fails the build if the folder names a flow or MFA type, or writes a literal word (`Text("…")`, `Button("…")`, `Label("…")`, `.accessibilityLabel("…")`; the previews file is the one exception).
- **One lock:** while a request runs, pass `isDismissLocked: true` on the modifier. Dragging down, tapping outside, the close button, Esc, the option rows and `auth0BottomSheetDismiss` all do nothing (`BottomSheetBehavior.acceptsDismiss`); the close button and rows are dimmed. It reaches them through the `auth0BottomSheetIsLocked` environment value, so there is no second flag to forget.
- **A tapped option closes the sheet, then acts:** the row closes the sheet and runs its `action` from the sheet's own dismissal, once it is gone, so an action that presents another sheet is never dropped. The caller doesn't touch the binding. Any view in the sheet can do the same with `@Environment(\.auth0BottomSheetDismiss)`: `dismiss()` or `dismiss(then: { … })`. A row that keeps the sheet up sets `closesSheet: false`. Opening or closing the sheet never sends anything.
- **Look comes from the theme** (`spacing`, `sizes`, `typography`, `colors`, `radius`): `colors.background.sheet` (the surface; `layerTop` unless a brand sets its own), `sizes.tapTarget`, `sizes.bottomSheetCloseCircle`, `sizes.bottomSheetMinHeight`, `sizes.bottomSheetMinWidth` (macOS), `radius.bottomSheet`, each also settable on the default token types. A disabled control uses `Auth0ControlOpacity.disabled`, the same as the Login buttons. No sizes or colours are written in the views.
- **Inputs in the sheet:** the sheet sets `auth0IsInBottomSheet`, and the Login inputs (`LoginInputField`, `LoginCodeField`, `LoginCheckbox`) pick their fill, idle outline and focus ring through `SheetFieldBorderStyle` (rules in the pure `SheetFieldBorder.choice`: error wins, then the dark-sheet look, then their usual one). "Dark" is the sheet's own colour (`SheetFieldBorder.isDark(luminance:)`), not the device's appearance, because a theme can be dark on a light device. The look is existing tokens: `background.layerBase` for the fill, `border.bold` for the outline and `text.regular` for the focus ring, because the sheet is `layerTop`, which is also `border.regular` in dark mode, and `border.subtle` is transparent. Read-only fields get it too. A new input that sits on the sheet uses the same helper; don't read `layerTop`, `border.regular`, `subtle` or `shadow` for a fill or an idle outline there, they melt into the surface.
- **Window height:** the sheet is sized against its window (iOS, visionOS) or the screen's visible area (macOS), read by a probe on the presenting view and again inside the sheet, so a rotation or a resized window is seen even when the presenting view doesn't change. Where the sheet is a window (macOS, visionOS) its height is the content's, held to 92% of that (`BottomSheetBehavior.windowedHeight`).
- **Structure:** what the sheet does lives in pure types with tests, and the modifier only draws and forwards events, like the toast: `BottomSheetBehavior` (the height rules), `BottomSheetPresentation` (the heights it measured, the detent the user chose, the keyboard, ready or not, and a reset when it goes; the user's drag, the keyboard and too-tall content stay apart so one never undoes another) and `BottomSheetFollowUp` (the action that waits for the dismissal). A change to detents, keyboard or dismissal goes there with a test, not in the modifier.
- **Accessibility:** the heading takes VoiceOver's focus once the sheet is ready (`screenHeadingFocusRequest`); the close button and heading stay pinned above the scrolling content (only the close button at accessibility text sizes). The escape gesture, and Esc (the close button is `.cancelAction`; on macOS `.onExitCommand` for a sheet without one), runs the close button's action, or closes a sheet without one, and does nothing while it is locked (`BottomSheetBehavior.escape`); give every sheet a title or a close button, so VoiceOver has a heading and Switch Control a control. The close glyph stops growing at `xxxLarge` inside its fixed circle and shows in the large content viewer; an option row's icon column scales with the text (`@ScaledMetric` on `sizes.iconMedium`); on visionOS the close button and rows have a hover effect.

### Toasts

There is one toast: `Auth0ToastView` and `.auth0Toast(_:edge:)` in `Toast/`. It serves the Embedded flows and the My Account screens ("Copied"). Don't write a second one.

- **Show one** by setting an `Auth0ToastMessage` on a `@State` or `@Published` binding that the screen passes to `.auth0Toast`. Set it on the screen the user lands on: the toast goes with its screen and doesn't come back with it.
- **Look** is an `Auth0ToastStyle`: `.success` (the design's check, the default) and `.notice` (small, dark, no icon), or a copy of either with another icon, `iconColor`, `background`, `foreground` or `layout` (`.card`, `.compact`). Colours are closures over `Auth0Theme`, so they follow dark mode and custom themes. No `Color` literals except where a caller picks a fixed colour on purpose.
- **Edge** is `.top` by default. The modifier's `edge:` is the screen's default, and a message's own `edge:` wins, so one screen can show both. The edge sets where the toast rests, which way it slides in, and which swipe dismisses it.
- **Time** is 4 s (5 s when the message wraps, at least 6 s with VoiceOver). A message's `duration:` is kept between 0 and 60 s. Keep it that way: don't ask for a toast that stays.
- **Structure:** the rules are in `ToastBehavior` and the life of a toast (announcement, timer, drag, replace, the screen leaving) is in `ToastPresenter`, both pure and tested on `ManualToastClock`. `Auth0ToastModifier` only draws and forwards events. A change to timing or lifecycle goes in the presenter with a test, not in the modifier.
- A toast is for a step that needs no decision. Errors and anything the user must read or act on use inline errors or `ErrorScreen`.
- **A flow host that swaps screens** owns a toast meant for the incoming screen, so it outlives the change. When that screen speaks the same words (after its heading), the host sets `isAnnounced = false` on the message, so VoiceOver hears them once.
- **Heading focus** (`ScreenHeadingFocus`): after a screen change, a host bumps `screenHeadingFocusRequest`, and a heading that opts in with `.screenHeadingFocus()` takes VoiceOver's focus.

## Security Guidelines

When working with authentication components:

### Sensitive Data Handling

- **Never log tokens or OTP codes** - Even in debug builds
- **Use Keychain** - Leverage `SimpleKeychain` for credential storage
- **Clear sensitive state** - Wipe OTP codes from memory after use
- **Screenshot protection** - Consider security for recovery codes display
- **Secure text entry** - Use appropriate secure fields for OTP input

### Token Management

- **Always use TokenProvider** - Never hardcode tokens
- **Token refresh** - Handle expired tokens gracefully
- **Audience validation** - Ensure correct audience for My Account APIs (`/me/` endpoint)
- **Scope requirements** - Use appropriate scopes (`enroll:authenticators`, `remove:authenticators`)

### Error Handling

- **Auth0 errors** - Use `Auth0UIComponentError` for consistent error types
- **Network errors** - Handle timeouts and connectivity issues
- **User-friendly messages** - Don't expose internal error details
- **Step-up flow** - Handle MFA-required errors by triggering Universal Login
- **Retry logic** - Allow users to retry failed operations

### Testing with Security

- **Mock credentials** - Use `MockTokenProvider` in tests
- **Never commit secrets** - Keep `Auth0.plist` out of version control (add to `.gitignore`)
- **Test error paths** - Verify proper handling of auth failures
- **Security test cases** - Test token expiration, invalid credentials, etc.

## Accessibility Guidelines

- **VoiceOver Labels**: All interactive elements have descriptive labels
- **Dynamic Type**: All text scales with user preferences
- **Contrast Ratios**: WCAG AA minimum for all text and interactive elements
- **Focus Management**: Logical VoiceOver and keyboard navigation order
- **Testing**: Run with Accessibility Inspector on all platforms
- **Platform-specific**: Respect platform conventions (iOS, macOS, visionOS)

## Common Pitfalls

- **State Management**: Avoid `@State` in ViewModels; use `@Published`
- **Memory Leaks**: Beware of strong reference cycles in closures (use `[weak self]`)
- **Main Thread**: Always update UI on `@MainActor`
- **Preview Crashes**: Provide mock dependencies in SwiftUI previews
- **Over-abstraction**: Don't create layers without clear benefit
- **Platform differences**: Test on all supported platforms (iOS, macOS, visionOS)
- **Token expiration**: Always handle token refresh in TokenProvider
- **Navigation state**: Use NavigationStore for coordinated multi-screen flows

## AI Agent Best Practices

When assisting with this codebase:

1. **Understand Auth0 Context**: This is not a generic UI SDK - all components integrate with Auth0 My Account APIs
2. **Follow MVVM + Clean Architecture**: Separate UseCases (Domain) from ViewModels (Presentation)
3. **Use Swift Concurrency**: `async`/`await` for all API calls, `@MainActor` for UI updates
4. **Protocol-First DI**: Define protocols before implementations, use constructor injection
5. **Security Awareness**: Never log sensitive data (tokens, OTP codes, recovery codes)
6. **TokenProvider Pattern**: Always use `TokenProvider` protocol for API credentials
7. **Error Handling**: Use `Auth0UIComponentError` for consistent error types
8. **Multi-Platform**: Consider iOS, macOS, and visionOS when making changes
9. **Universal Login**: Understand step-up authentication flows
10. **Documentation**: Include usage examples and platform-specific considerations
11. **Testability**: Design for dependency injection and unit testing

### Common MFA Implementation Patterns

- **Two-phase enrollment**: Start (get challenge) → Confirm (verify response)
- **State machine**: Use enum-based states (idle → loading → success/error)
- **Navigation**: Use `NavigationStore` for coordinated flows
- **Validation**: Validate input (phone numbers, OTP codes) before API calls
- **User feedback**: Use `.auth0Toast(_:edge:)` (`Toast/`) for success and "Copied"-style notices, `ErrorScreen` for failures
- **Platform conventions**: Follow iOS/macOS/visionOS design guidelines

## Example Workflows

### Adding a New MFA Factor Type

Let's say you need to add support for a new MFA factor type (e.g., WebAuthn):

> **Scope:** this example is a My Account enrollment screen (ViewModel + UseCases), where a full-screen `ProgressView`
> is the pattern today. A factor in **Embedded Login** is built differently: a state machine, a session, a model and a
> screen (see "MFA in Embedded Login: Layering Rules"), and its screens show progress on the button that triggered
> the request (see "Loading Indicators" there).

```swift
// 1. Define Domain Use Cases
protocol StartWebAuthnEnrollmentUseCase {
    func execute() async throws -> WebAuthnChallenge
}

protocol ConfirmWebAuthnEnrollmentUseCase {
    func execute(credentialId: String, attestation: Data) async throws
}

// 2. Implement Use Cases (calling Auth0 My Account APIs)
final class DefaultStartWebAuthnEnrollmentUseCase: StartWebAuthnEnrollmentUseCase {
    private let tokenProvider: TokenProvider
    private let session: URLSession
    private let domain: String

    init(tokenProvider: TokenProvider,
         session: URLSession = .shared,
         domain: String) {
        self.tokenProvider = tokenProvider
        self.session = session
        self.domain = domain
    }

    func execute() async throws -> WebAuthnChallenge {
        // Get API credentials via TokenProvider
        let credentials = try await tokenProvider.fetchAPICredentials(
            audience: "https://\(domain)/me/",
            scope: "enroll:authenticators"
        )

        // Make API call to Auth0 My Account API
        var request = URLRequest(url: URL(string: "https://\(domain)/me/authenticators/webauthn")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credentials.accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw Auth0UIComponentError.apiError
        }

        // Parse and return WebAuthnChallenge
        let decoder = JSONDecoder()
        return try decoder.decode(WebAuthnChallenge.self, from: data)
    }
}

// 3. Create ViewModel
@MainActor
final class WebAuthnEnrollmentViewModel: ObservableObject {
    @Published private(set) var state: EnrollmentState = .idle
    @Published private(set) var challenge: WebAuthnChallenge?

    private let startUseCase: StartWebAuthnEnrollmentUseCase
    private let confirmUseCase: ConfirmWebAuthnEnrollmentUseCase

    init(startUseCase: StartWebAuthnEnrollmentUseCase,
         confirmUseCase: ConfirmWebAuthnEnrollmentUseCase) {
        self.startUseCase = startUseCase
        self.confirmUseCase = confirmUseCase
    }

    func startEnrollment() async {
        state = .loading
        do {
            challenge = try await startUseCase.execute()
            state = .challengeReceived
        } catch {
            state = .error(Auth0UIComponentError.from(error))
        }
    }

    func confirmEnrollment(credentialId: String, attestation: Data) async {
        state = .confirming
        do {
            try await confirmUseCase.execute(credentialId: credentialId, attestation: attestation)
            state = .completed
        } catch {
            state = .error(Auth0UIComponentError.from(error))
        }
    }
}

// MARK: - Enrollment State
extension WebAuthnEnrollmentViewModel {
    enum EnrollmentState: Equatable {
        case idle
        case loading
        case challengeReceived
        case confirming
        case completed
        case error(Auth0UIComponentError)

        static func == (lhs: EnrollmentState, rhs: EnrollmentState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.loading, .loading),
                 (.challengeReceived, .challengeReceived),
                 (.confirming, .confirming), (.completed, .completed):
                return true
            case (.error, .error):
                return true
            default:
                return false
            }
        }
    }
}

// 4. Create SwiftUI View
struct WebAuthnEnrollmentView: View {
    @StateObject private var viewModel: WebAuthnEnrollmentViewModel

    init(viewModel: @autoclosure @escaping () -> WebAuthnEnrollmentViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        ZStack {
            switch viewModel.state {
            case .idle, .loading:
                ProgressView("Starting WebAuthn enrollment...")
            case .challengeReceived:
                webAuthnPrompt
            case .confirming:
                ProgressView("Confirming enrollment...")
            case .completed:
                completionView
            case .error(let error):
                ErrorScreen(error: error, retry: {
                    await viewModel.startEnrollment()
                })
            }
        }
        .task {
            await viewModel.startEnrollment()
        }
        .navigationTitle("WebAuthn Setup")
    }

    private var webAuthnPrompt: some View {
        VStack(spacing: 20) {
            Image(systemName: "person.badge.key.fill")
                .font(.system(size: 60))
                .foregroundColor(.blue)

            Text("Touch your security key")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Follow your browser's prompts to register your security key")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private var completionView: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(.green)

            Text("WebAuthn enrolled successfully")
                .font(.title2)
                .fontWeight(.semibold)
        }
    }
}

// 5. Add Unit Tests
@MainActor
final class WebAuthnEnrollmentViewModelTests: XCTestCase {
    var sut: WebAuthnEnrollmentViewModel!
    var mockStartUseCase: MockStartWebAuthnEnrollmentUseCase!
    var mockConfirmUseCase: MockConfirmWebAuthnEnrollmentUseCase!

    override func setUp() {
        super.setUp()
        mockStartUseCase = MockStartWebAuthnEnrollmentUseCase()
        mockConfirmUseCase = MockConfirmWebAuthnEnrollmentUseCase()
        sut = WebAuthnEnrollmentViewModel(
            startUseCase: mockStartUseCase,
            confirmUseCase: mockConfirmUseCase
        )
    }

    override func tearDown() {
        sut = nil
        mockStartUseCase = nil
        mockConfirmUseCase = nil
        super.tearDown()
    }

    func testStartEnrollmentSuccess() async {
        // Given
        let challenge = WebAuthnChallenge(challenge: "test-challenge")
        mockStartUseCase.result = .success(challenge)

        // When
        await sut.startEnrollment()

        // Then
        XCTAssertEqual(sut.state, .challengeReceived)
        XCTAssertEqual(sut.challenge, challenge)
    }

    func testStartEnrollmentFailure() async {
        // Given
        mockStartUseCase.result = .failure(Auth0UIComponentError.networkError)

        // When
        await sut.startEnrollment()

        // Then
        if case .error(let error) = sut.state {
            XCTAssertEqual(error, .networkError)
        } else {
            XCTFail("Expected error state")
        }
    }

    func testConfirmEnrollmentSuccess() async {
        // Given
        mockConfirmUseCase.result = .success(())
        sut.state = .challengeReceived

        // When
        await sut.confirmEnrollment(credentialId: "test-id", attestation: Data())

        // Then
        XCTAssertEqual(sut.state, .completed)
    }

    func testConfirmEnrollmentFailure() async {
        // Given
        mockConfirmUseCase.result = .failure(Auth0UIComponentError.invalidCredentials)
        sut.state = .challengeReceived

        // When
        await sut.confirmEnrollment(credentialId: "test-id", attestation: Data())

        // Then
        if case .error(let error) = sut.state {
            XCTAssertEqual(error, .invalidCredentials)
        } else {
            XCTFail("Expected error state")
        }
    }
}

// 6. Create Mock for Testing
final class MockStartWebAuthnEnrollmentUseCase: StartWebAuthnEnrollmentUseCase {
    var result: Result<WebAuthnChallenge, Error>!
    var executeCallCount = 0

    func execute() async throws -> WebAuthnChallenge {
        executeCallCount += 1
        return try result.get()
    }
}
```

### Integrating Components in Your App

```swift
import SwiftUI
import Auth0UniversalComponents

struct AccountSettingsView: View {
    var body: some View {
        NavigationView {
            List {
                Section("Security") {
                    NavigationLink(destination: MyAccountAuthMethodsView()) {
                        Label("Authentication Methods", systemImage: "lock.shield")
                    }
                }

                Section("Privacy") {
                    NavigationLink(destination: Text("Privacy Settings")) {
                        Label("Privacy", systemImage: "hand.raised")
                    }
                }
            }
            .navigationTitle("Account Settings")
        }
    }
}
```

The `MyAccountAuthMethodsView` provides the complete MFA management experience:
- Lists all enrolled factors
- Allows enrollment in new factors (TOTP, Push, SMS, Email, Recovery Codes)
- Enables deletion of factors
- Handles errors and step-up authentication automatically
- Works seamlessly across iOS, macOS, and visionOS

### Implementing Custom TokenProvider

```swift
import Auth0
import Auth0UniversalComponents

final class MyTokenProvider: TokenProvider {
    private let credentialsManager: CredentialsManager

    init(credentialsManager: CredentialsManager) {
        self.credentialsManager = credentialsManager
    }

    func fetchAPICredentials(audience: String, scope: String) async throws -> APICredentials {
        return try await withCheckedThrowingContinuation { continuation in
            credentialsManager.credentials(
                withScope: scope,
                minTTL: 60
            ) { result in
                switch result {
                case .success(let credentials):
                    let apiCredentials = APICredentials(
                        accessToken: credentials.accessToken,
                        tokenType: credentials.tokenType ?? "Bearer"
                    )
                    continuation.resume(returning: apiCredentials)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

// Usage in app initialization
@main
struct MyApp: App {
    let credentialsManager = CredentialsManager(authentication: Auth0.authentication())

    init() {
        let tokenProvider = MyTokenProvider(credentialsManager: credentialsManager)
        Auth0UniversalComponentsSDKInitializer.initialize(tokenProvider: tokenProvider)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

## Support & Resources

- **Sample App**: See `AppUIComponents` target for working examples
- **Auth0 My Account API**: [Documentation](https://auth0.com/docs/api/my-account)
- **Auth0.swift SDK**: [GitHub Repository](https://github.com/auth0/Auth0.swift)
- **Issue Tracker**: Report bugs and request features
- **Security Issues**: Use [Responsible Disclosure Program](https://auth0.com/responsible-disclosure-policy)

---

*This document should be updated as the SDK evolves. Last updated: 2025-12-23*
