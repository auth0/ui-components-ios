# Change Log

## Unreleased

**Added**

- **An internal bottom sheet for multi-factor set-up.** `Auth0BottomSheet`, `.auth0BottomSheet(isPresented:isDismissLocked:size:onDismiss:)` and `Auth0BottomSheetOptions` are the one sheet the SDK's own screens will use. By default it is as tall as its content (full height, with a scrolling body and a pinned footer, when the content needs more), and it grows while a field in it has the keyboard. With `size: .half` (half the screen) or `size: .tall` (about two thirds) it keeps that height, for a short step such as a phone number or a code, or one with more to read such as a recovery code; the footer then moves up under the content while the keyboard is up, so it is never behind it, and at an accessibility text size the sheet takes the height of its content instead. It has an optional close button that stays pinned above the content, an optional footer, and a list of choices with dividers; a chosen row closes the sheet and acts once it is gone. At an accessibility text size only the close button stays pinned: the heading and the footer scroll with the content, so the content always has room. Esc and the VoiceOver escape gesture do what the close button does, or close a sheet that has none. One lock (`isDismissLocked`) stops dragging, tapping outside, the close button, Esc, the rows and the content's own request to close while a request runs. It takes every word from its caller. It is internal and nothing uses it yet, so **apps see no change**.
- **Theme tokens for the sheet** (additions with defaults, so an existing custom theme keeps compiling): `sizes.bottomSheetCloseCircle` (40), `sizes.bottomSheetMinHeight` (220), `sizes.bottomSheetMinWidth` (380, macOS), `radius.bottomSheet` (20) and `colors.background.sheet`, the sheet's surface (white in light mode, as today's top layer, and #18181B in dark mode, so its text reads at 4.5:1 or more; a custom background type gets its own `layerTop`). Each one can also be set on the default token types: `DefaultAuth0SizeTokens(bottomSheetMinHeight:)`, `DefaultAuth0RadiusTokens(bottomSheet:)`, `DefaultAuth0BackgroundColorTokens(sheet:)`.
- **A theme token for inputs in the sheet.** `colors.border.fieldOnSheet` (an addition with a default, `border.bold`, so an existing custom theme keeps compiling; also settable with `DefaultAuth0BorderColorTokens(fieldOnSheet:)`) is the idle outline of an input inside the bottom sheet in dark mode: #FAFAFA, the design system's inverse colour, 17:1 on the sheet.

**Fixed**

- **Inputs in the bottom sheet couldn't be seen in dark mode.** The code boxes, text and phone fields, the recovery-code field and the unticked checkbox had outlines the colour of the sheet (or transparent), so only their text showed. Inside the sheet in dark mode they now have the `border.fieldOnSheet` outline, and their focus ring uses it too. A rejected input keeps its error outline, a verified value keeps its soft one, and light mode and every screen outside the sheet look as before. The sheet is internal and nothing uses it yet, so **apps see no change**.
- **A tall bottom sheet on macOS is held to the screen.** It was as tall as its content, even past the bottom of the screen, and never scrolled. It now takes at most 92% of the height of the screen's visible area, and its content scrolls.
- **The bottom sheet follows a rotation or a resized window.** When the view the sheet was attached to did not change size (a button, a row), the sheet kept the old window height, so it could be too tall or too short after turning the device or resizing an iPad window. The sheet now reads the height of its own window.
- **The options in a bottom sheet** place their dividers by comparing each row with the last one, not by counting.
- **A bottom sheet with no title and no close button** still closes with the VoiceOver escape gesture, Esc or a swipe down (and does nothing while locked); the rule is now a tested one, and the type's documentation asks for a title or a close button, which give VoiceOver a heading and Switch Control a control to name.
**⚠️ Breaking** (beta)

- **Auth0.swift 4.0.0-beta.6, and a higher minimum OS.** Swift Package Manager and Carthage now use exactly Auth0.swift `4.0.0-beta.6`, up from `4.0.0-beta.5`. Auth0.swift 4.0.0-beta.6 itself requires **iOS 17 and macOS 14**, so this SDK's minimum goes from iOS 16 / macOS 13 to **iOS 17.0 / macOS 14.0** (visionOS stays 1.0). The minimum applies to the whole package, the My Account screens included, even for an app that never uses Embedded Login. Carthage users must rebuild every platform slice: `carthage update --use-xcframeworks --platform iOS,macOS,visionOS`. The SDK pins exactly this beta because the Embedded Auth API still changes between betas. `Cartfile.resolved` also moves SimpleKeychain to `1.4.0` and JWTDecode.swift to `4.1.0`, the versions Auth0.swift beta.6 requires; they raised their own minimums to iOS 17 and macOS 14, which is why Auth0.swift, and so this SDK, cannot stay lower.
- **Behaviour changes in the Embedded screens.** No API changed, but these public screens (`EmbeddedSignupView`, `EmbeddedLoginView` and its MFA steps) now behave differently, so check any UI tests or support scripts that expect the old behaviour:
  - **A password found in a data breach, where the tenant keeps the sign-up open, and a pre-registration Action's refusal (`api.validation.error`) now keep the user on the password screen** instead of ending the sign-up and asking for the email or phone code again. A breached password is cleared from the field ("Choose a different one"); the Action's refusal shows above **Create account** and leaves the field as it is, since it may be about something else. On the passkey screen, an Action's refusal stays there too, and **Try again** uses the offer that came with it. The sign-up still ends when the server ends it.
  - **An Auth0 Action's own message is shown.** When a pre-registration Action refuses a sign-up with `api.access.deny` or `api.validation.error`, the sign-up shows the message the Action set (`customErrorMessage`), as written, instead of a fixed sentence; when it set none, the fixed sentence stays. The login does the same for an Action that denies a sign-in, and so does multi-factor authentication: the message reaches the error screen and `.onMfaError` as `MfaError.unexpected(customErrorMessage)`. Show it, and don't log it: it is text your tenant wrote. The SDK never logs it.
  - **Too many codes requested is a rate limit in the login too.** On the code screen, too many Resend taps now says "Too many attempts. Please try again later." inline, like the other rate limits, instead of a full screen with the server's `too_many_resend_attempts`.
- **The engine can set a factor up, not only check one (internal).** A factor can say it sets something up (`isEnrollment`), that its screen rises on a bottom sheet over the list (`presentation == .sheet`), and when it is busy (`isBusy`, which locks the sheet). A list of ways to set up has its own heading, "Add a way to verify it’s you" (`AuthenticatorListModel.Header.enroll`), and a row can carry a word such as "Set up" in place of the chevron (`Row.actionTitle`, in the link colour). The sheet keeps the list behind it, and dismissing it goes back to the list. No factor uses this yet, so apps see no change.
- **A factor that sets a phone up (internal).** `PhoneEnrollmentFactor` asks for a phone number, sends a text, and takes the 6-digit code, through a transport protocol, with a pure state machine for the number step (a number the server refuses or too many messages stay on the number; a lost connection keeps it for another try) and the existing phone-code step for the code, behind one seam file. Its row in the list reads **Phone** · "Get a code by text message" · **Set up**. Words are in `messages.phoneEnrollment` (public, like the other factors' words), the model is `PhoneEnrollmentModel` and the factor id is `.phoneEnrollment`. Nothing plugs it in yet, so apps see no change.

**Changed**

- **Sign-up reads the answers Auth0.swift 4.0.0-beta.6 names.** `invalid_phone` and `too_many_resend_attempts` are reasons of their own now, and so are a password found in a data breach and a pre-registration Action's refusal. A number the server refuses still comes back to the form with "Please enter a valid phone number", and too many codes requested still ends the sign-up. The two old text-matching branches for these answers are gone. What the user sees for the new ones is under **⚠️ Breaking**.
- **A limit of verification methods in words.** A user who has reached the limit of verification methods (`too_many_authenticators`) is told so in words, not by its code.
- **`PhoneCodeChallengeModel` has a new property, `isResending`** (default `false`, so existing code keeps compiling): `true` while a new code is being sent. The set-up sheet for a phone stays put meanwhile, so a swipe down can't drop the answer and still send the text. Closing the set-up and opening it again no longer sends a second text to the same number before the wait is over (it says too many requests, as the server would); another number is not held back. A number pasted with a non-breaking space, a non-breaking hyphen or invisible direction marks is read as the number it is.
- **The push approval reads the new `verifyOob(pollInMs:uri:)` shape.** No change for apps.
- **`AuthenticatorListModel.Header` has a new case, `.enroll`**, for the list of ways to set up an extra step. An app that switches over `Header` in its own list screen needs a case for it (beta).
- **A sheet with nothing behind it can't be closed.** A factor that rises on a sheet but has no list of factors to go back to (a single check) now fills the screen, so the close button and the swipe down can't leave the user on a sheet that does nothing. A late close from an earlier sheet can no longer send the current one back to the list, and a menu is headed "Add a way to verify it's you" only when every row sets something up. The "Set up" word at the end of a row stays on one line, and VoiceOver drops it while the row shows progress.
- **Docs:** the iOS 16.6 / macOS 13.5 passkey notes in the README and EXAMPLES no longer apply, since the SDK's minimum is above them, and the list of what to check when the passkey button doesn't show is one shorter. The Compatibility table has a row for this release, and the "Auth0.swift is pinned" note names beta.6 and the new minimum.

**Fixed**

- **"Try again" on the passkey screen of a sign-up with no password.** After a lost connection while "Continue without passkey" was creating the account, "Try again" ended the sign-up if an Action then refused the account. It now returns to the passkey screen with the Action's message and the new offer, as the first attempt does. With an optional password left out ("Continue without password"), it returns to the passkey screen, not the password screen.
- **Embedded Login and sign-up requests now identify this library** in the `Auth0-Client` header (name and version, with Auth0.swift's), as the My Account requests already do. No API change.

**Internal**

- The code checks (phone, email, authenticator app) read the answers that don't belong to them from one place (`isWrongCode`), so the next Auth0.swift sub-reason is one edit, not three. The push check reads its own, smaller set.
- The `#available` checks and `@available` marks that the new minimum makes always true are removed (the passkey ones, the toast announcement, the copy announcement, `onChange`, the new-password field and the scroll bounce), and with them the iOS 16 branches they guarded. The My Account screens and the sample app move from the one-parameter `onChange(of:perform:)`, deprecated from iOS 17, to the two-parameter form, with the same behaviour.
- A refusal of the account that keeps the sign-up open comes with the menu of the server's answer (`SignupRefusal`, internal), so a passkey offered after it is the new one, never the one the refusal spent.

## [1.0.0-beta.8](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.8) (2026-12-14)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.7...1.0.0-beta.8)

**Added**

- **Embedded sign-up with a passkey (opt-in).** With `EmbeddedSignupView(passkey: .offered)`, or `EmbeddedLoginView(passkey: .offered)` for the sign-up its "Sign up" link opens, a connection that offers a passkey gets a **Create a passkey** screen: who the account is for, three reasons to use one, **Create a passkey** (the system sheet) and **Continue without a passkey**. It follows the last verified code when the connection collects no password, or **Continue without password** when the password is optional; a required password is never replaced, and an account gets one credential, never both. A passkey that wasn't created (the sheet closed or couldn't run, or the server didn't take it) says so above the button, which reads **Try again**; after a lost connection the passkey isn't sent again and only going on without one stays. Needs the same setup as passkey sign-in. See "Sign up with a Passkey" in EXAMPLES.md.

**Changed**

- **"Continue with Username" on the first screen.** The first screen's button for signing in with a username now reads **Continue with Username** instead of **Continue with Password**, because the screen it opens asks for a username, and it shows a person icon instead of the password's key. Only that button changes: **Continue with a password** on the code screens keeps the key.
- **A sign-up that requires a passkey** is now offered when the app passes `passkey: .offered`; with the default `.hidden` it is still treated as unavailable, and an optional passkey is still left out.

**Pull requests**
- Embedded sign-up with a passkey (opt-in) [\#134](https://github.com/auth0/ui-components-ios/pull/134), [\#135](https://github.com/auth0/ui-components-ios/pull/135), [\#137](https://github.com/auth0/ui-components-ios/pull/137), [\#138](https://github.com/auth0/ui-components-ios/pull/138) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Embedded Login: Continue with Username on the first screen [\#139](https://github.com/auth0/ui-components-ios/pull/139) ([gokul-bvb](https://github.com/gokul-bvb))

## [1.0.0-beta.7](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.7) (2026-12-08)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.6...1.0.0-beta.7)

**⚠️ Breaking** (beta)

- **Auth0.swift 4.0.0-beta.5.** Swift Package Manager and Carthage now use exactly Auth0.swift `4.0.0-beta.5`, up from `4.0.0-beta.3`. Auth0.swift beta.4 and beta.5 changed `confirmSignup` and the `.signup` / `.confirmSignup` next actions, so this release doesn't build against an earlier version. If your app also depends on Auth0.swift directly, move it to `4.0.0-beta.5`. Nothing changes for users: sign-in and sign-up work as before.

**Added**

- **Embedded Login: sign in with a passkey.** When the tenant offers one, the first screen lists **Continue with passkey** under **OR**, and one tap signs the user in with the system passkey sheet, with nothing typed. It's off by default: once your app is set up for passkeys (a custom domain as its `Domain`, its Team ID and bundle ID in the Auth0 application's Device Settings, and an Associated Domains `webcredentials:` entry), pass `EmbeddedLoginView(passkey: .offered)`. The button then shows first under **OR** when the tenant offers a passkey and the OS supports it (iOS 16.6, macOS 13.5, visionOS 1). Closing the sheet changes nothing; a passkey the server can't verify, or a lost connection, says so at the end of the buttons, and the next tap uses a new challenge. Multi-factor authentication follows when the policy asks for it. See "Sign in with a Passkey" in EXAMPLES.md.
- **Sign-up with a password.** When the connection collects a password, `EmbeddedSignupView` (and the "Sign up" link of `EmbeddedLoginView`) asks for one after the last identifier is verified, on a **Create a password** screen, with no change to your code. The connection's rules (the shortest length, and the kinds of characters it must contain) are listed under the field and ticked as they are met, and **Create account** turns on once they all are. The server decides: a password it turns down stays on the screen with "This password isn't allowed. Choose a different one." An optional password can be left out with **Continue without password**. A password that appears in a data breach ends the sign-up. After a lost connection, **Try again** sends the same password again; it is kept in memory only while that request is pending. Works with an email, a phone number, or both. The field offers AutoFill's strong-password suggestion.
- **PKCE for Embedded Login and sign-up.** With Auth0.swift `4.0.0-beta.5`, the first request of every Embedded Login and sign-up sends a PKCE challenge, and the code is exchanged for credentials only with its matching verifier, which the SDK keeps in memory for that sign-in. There is nothing to configure and no API change.

**Changed**

- **"Email verified" and "Phone number verified" before the password too.** Every verified code now says so on the screen that follows it: the other identifier's, as before, or now the password screen, so a sign-up with a password gets "Email verified" (and, with a phone number too, "Phone number verified") before the password. None shows when the code creates the account at once, including when an optional identifier is left out: "Account created" comes first. Creating the account from the password screen, or continuing without a password, says "Account created" through `onAccountCreated` as before.
- **A sign-up that requires a passkey isn't offered.** Auth0.swift `4.0.0-beta.5` lets a connection ask for a passkey at sign-up, which `EmbeddedSignupView` can't create yet. When the connection requires one, the sign-up is treated as unavailable, like one that requires an identifier it has no screen for. An optional passkey is left out, and the account is created without it.

**Pull requests**
- Move to Auth0.swift 4.0.0-beta.5 and add PKCE support [\#124](https://github.com/auth0/ui-components-ios/pull/124) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Embedded sign-up with a password [\#122](https://github.com/auth0/ui-components-ios/pull/122) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Embedded Login: sign in with a passkey (opt-in) [\#125](https://github.com/auth0/ui-components-ios/pull/125), [\#127](https://github.com/auth0/ui-components-ios/pull/127), [\#128](https://github.com/auth0/ui-components-ios/pull/128), [\#129](https://github.com/auth0/ui-components-ios/pull/129), [\#130](https://github.com/auth0/ui-components-ios/pull/130), [\#131](https://github.com/auth0/ui-components-ios/pull/131) ([Sudhanshu96](https://github.com/Sudhanshu96))

## [1.0.0-beta.6](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.6) (2026-12-01)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.5...1.0.0-beta.6)

**Added**
- Fix/multi identifier signup review [\#111](https://github.com/auth0/ui-components-ios/pull/111) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Feat/embedded multiple identifier signup [\#110](https://github.com/auth0/ui-components-ios/pull/110) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Feature/embedded login via voice otp [\#107](https://github.com/auth0/ui-components-ios/pull/107) ([Sudhanshu96](https://github.com/Sudhanshu96))
- Added Toast Component [\#100](https://github.com/auth0/ui-components-ios/pull/100) ([Sudhanshu96](https://github.com/Sudhanshu96))

**⚠️ Breaking** (beta)

- **Swift Package Manager no longer resolves Auth0.swift 4.0.0-beta.4.** `Package.swift` required Auth0.swift `from: "4.0.0-beta.3"`, so a fresh resolution picked up beta.4, which changed `confirmSignup` and `NextAction.signup` and doesn't build with this version. It now requires exactly `4.0.0-beta.3`, the version the Cartfile pins. If your app also depends on Auth0.swift directly, keep it at `4.0.0-beta.3`.

**Added**

- **A toast you can restyle.** New `Auth0ToastView`, a short message with an icon on a raised surface, and `.auth0Toast(_:edge:)`, which shows an `Auth0ToastMessage` over a screen and dismisses it on its own. The look is an `Auth0ToastStyle`: `.success` (the design's green check, the default) or `.notice` (a small dark toast with no icon), or your own icon, icon colour, background and text colour (given from the theme, so they follow dark mode) and `.card` or `.compact` layout. `Auth0ToastMessage("Copied", icon: nil)` drops the icon. `edge: .bottom`, on the modifier or on a single message (the message wins), shows it at the bottom, coming in from below and dismissed by a swipe down. A message can set its own `duration` (kept between 0 and 60 s; a value that isn't a number counts as none). The toast goes when its screen goes, and a swipe away from its edge dismisses it. New size tokens `toastMinHeight` and `toastMaxWidth`; a custom theme written before them keeps compiling.
- **Embedded sign-up with an email and a phone number.** When the connection asks for both, `EmbeddedSignupView` shows one form with an Email and a Phone field, each marked required or optional, with **Continue** (an optional field is left out by leaving it empty), with no change to your code. The first identifier is sent and confirmed with its code, then the other is sent without a tap, and the account is created once the server says every required identifier is verified. **Edit** or Back on a code screen returns to the form, with the verified identifier shown greyed and read-only, and only what changed is sent again. A value the server turns down returns to the form with the message under it; the user fixes it, or leaves an optional one empty to go on without it. When the server closes the session over a number or email it found invalid, the sign-up ends with a message naming it, and only **Start over** follows. A sign-up with one identifier is unchanged.
- **"Email verified" when the sign-up goes on to the phone number.** In a sign-up with an email and a phone number, once the first code is verified and the other identifier's screen comes next (the screen that asks how to get the code, or its code screen), a success toast at the top says "Email verified" (or "Phone number verified"). There is none when the code leads straight to the account, nor in a sign-up with one identifier. VoiceOver reads it once, after the new screen's heading.
- **Sign-up tells the app when it creates an account.** New optional `onAccountCreated` on `EmbeddedSignupView` and `EmbeddedLoginView` (for an account created from its "Sign up" link), called on the main actor, once, right after `onAuthenticated` took the credentials of a new account, so the app can show "Account created" on its next screen, for example with `.auth0Toast(_:edge:)`. It applies to every way an account is created (one identifier or two). It isn't called for a sign-in, when the email or number already had an account and the server signed that user in, or when `onAuthenticated` throws. It defaults to `nil`, so existing callers are unchanged.
- `LoginInputField` has a new `isReadOnly` parameter (default `false`) that draws a value that can't be changed with a lighter surface, muted text and no shadow. The sign-up form uses it for a verified email or phone number.
- **Embedded Login: sign in with a phone number by voice call.** A phone number that takes both a text and a call is asked **Choose how to get your code** (**Text message** or **Voice call**, then **Continue**) before anything is sent, and the code screen reads **Calling …** for a call. A number that takes only calls is now called at once (and the password screen's code button reads **Call me with a code** when the server lists calls first); it used to get "We couldn't send your code." **Resend Code** repeats the way the code was sent, and Back from the code returns to the choice. A password the server also offers stays under **Continue**. No new public API. See "Sign in with a Phone Number" in `EXAMPLES.md`.

**Changed**

- **An optional identifier's code is always verified.** The sign-up no longer offers to create the account without it, on the code screen, the screen that asks how to get the code, the form or the error screen. To go on without an optional identifier, tap **Edit**, clear its field and Continue. `LoginCodeScreen` and `LoginErrorScreen` lose the parameters 1.0.0-beta.6 gave them for this (`skipTitle`, `onSkip`, `skipHint`; `secondaryTitle`, `onSecondary`, `isSecondaryLoading`): remove them from your calls.
- **A connection that requires one identifier and allows another now starts on the form** (with the Email and Phone fields) instead of on the required identifier's entry, and **a connection that requires both no longer shows "Sign-up isn't available"**. A connection with a single identifier is unchanged.
- **Sign-up's code screens say what they verify.** The title and the field are now "Verify your email" and "Verify your phone number", where both used to say "Enter the 6-digit code", so the second of two code screens is a new screen for VoiceOver.
- **The error screen scrolls, and the primary button grows with large text.** `LoginErrorScreen` scrolls when its title, message and buttons are taller than the screen, and `LoginPrimaryButton` is at least a tap target tall and taller when its title wraps, instead of a fixed height. At the default text size nothing changes.
- **Sign-up hands credentials over once.** They go to `onAuthenticated` one time only: a request that outlives its screen is cancelled, and a second delivery is refused as "couldn't be saved". What was typed is wiped when the sign-up ends.
- **One toast.** The My Account "Copied" message (recovery code, authenticator secret) now uses the new toast, in the `.notice` style at the bottom, so it looks as it did, and is also announced to VoiceOver and follows Reduce Motion. The older toast (`Toast`, `ToastView`, `ToastModifier`, `ToastStyle`, `toastView(toast:)`, all internal) is removed.
- **One "Choose how to get your code" screen for sign-in and sign-up.** Sign-up's choice screen is now the sign-in's: **Continue** sits under the two buttons, as in the design, the buttons stack at accessibility text sizes, and the choice is announced as a group. On a call, the resend button reads **Call again**: `LoginResendButton(title:)` and `LoginCodeScreen(resendTitle:)` are new, with defaults that keep the old words.

**Fixed**

- **Sign-up and sign-in accessibility.** The text of a rejected field and of a rejected code is no longer red on the pink fill (2:1 in dark mode): the border, the fill and the message say it is wrong. A verified value is easier to read. Input fields and the phone field grow with large text, and the phone field stacks its country button above the number at accessibility sizes. **Continue** says "Loading" while it works. Each code box says "Digit 2 of 6" and its value. The form that comes back with a rejected number reads the error, and announcements now reach macOS too.
- **A code that expired no longer loses its message.** After Edit and Continue, or Try again after a lost connection, the code screen still says the code expired instead of showing a disabled Verify with no reason.
- **A request cancelled when its screen goes away** is no longer shown as a failure, and a code that was already accepted is resumed by **Try again**.

## [1.0.0-beta.5](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.5) (2026-11-23)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.4...1.0.0-beta.5)

**Added**

- **Embedded Login has a new entry screen with a way into sign-up.** A logo, a title, the field with Continue, and a "Sign up" link when the tenant offers it, which opens sign-up in place. The top bar has a back arrow on every screen, so the flow fits inside an app's own navigation. New `EmbeddedLoginView(signup:)`: `.offered` (the default) or `.hidden`.
- **The entry screen is composable.** `.embeddedEntry(_:)` sets an `EmbeddedEntryConfiguration` (logo, layout, words and link colour), and `.embeddedEntryLogo`, `.embeddedEntryLayout` and `.embeddedEntryMessages` change one part at a time. `EmbeddedEntryLayout` offers `.centered`, `.top` or your own.
- **The theme carries the brand.** New `Auth0Theme.brand` (`Auth0BrandTokens`, `DefaultAuth0BrandTokens(logo:logoLabel:)`) sets the logo for every entry screen at once. It defaults to the Auth0 logo. `.embeddedEntryLogo(.hidden)` removes it.
- **New design tokens.** `colors.foreground` (`linkPrimary`, `success`, `error`), `border.elevation`, and the sizes `tapTarget`, `logoHeight`, `statusIcon`, `navigationIcon`, `borderWidth`, `borderWidthStrong`, `focusRingWidth` and `errorRingWidth`. A custom theme written before them keeps compiling. The Embedded Login screens now use tokens instead of fixed values. See "Theme System".
- **Embedded sign-up with an email.** New `EmbeddedSignupView(connection:onAuthenticated:)`: the user enters their email, confirms it with a one-time code and creates the account. The credentials go to `onAuthenticated` once, and the SDK stores nothing. A connection that needs more than one identifier isn't supported yet.
- **Embedded sign-up with a phone number.** `EmbeddedSignupView` also signs a user up with a phone number, when the connection takes one, with no change to your code. A number that takes both a text and a call first asks how the user wants the code ("Choose how to get your code": **Text message** or **Voice call**); a number that takes one is sent it at once. The code screen then works as the email's does, with **Resend Code** after the wait, by the way the user chose. A code that timed out is replaced from the same screen.
- Pull requests: [\#94](https://github.com/auth0/ui-components-ios/pull/94), [\#95](https://github.com/auth0/ui-components-ios/pull/95) and [\#97](https://github.com/auth0/ui-components-ios/pull/97) ([Sudhanshu96](https://github.com/Sudhanshu96))

**Changed**

- `LoginErrorScreen`, `LoginNoMethodsScreen` and `LoginSuccessScreen` now follow the theme.
- An `EmbeddedLoginView` that comes back on screen no longer restarts the sign-in.
- **The error red and the "Sign up" / "Log in" link are lighter in dark mode**, so they read clearly on the dark background (`Foreground/Error` and `Foreground/LinkPrimary` have a dark variant).
- **Sign-up creates the account as soon as the code is verified.** There is no "Email verified." or "Phone verified." screen to continue from, and the credentials go to `onAuthenticated` at that point. If the connection drops while the account is being created, **Try again** creates it without asking for the code again.

**Fixed**

- **The Resend countdown now reaches zero.** On code screens it stopped one second short, so **Resend Code** never came on, and the same happened to "Email me a code in Ns" on the password screen. Both come on when the wait is over.

## [1.0.0-beta.4](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.4) (2026-11-17)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.3...1.0.0-beta.4)

**⚠️ Breaking** (beta)

> Apps that pin Auth0.swift to an earlier `4.0.0` beta, or depend on it directly, must move to `4.0.0-beta.3` or later before taking this release.

- **Requires Auth0.swift `4.0.0-beta.3` or later 4.x** (it was `4.0.0-beta.1`), the first release with the Embedded Authorization APIs for signing in with a password and for the new multi-factor steps. Swift Package Manager now requires `from: "4.0.0-beta.3"`, and Carthage pins `"4.0.0-beta.3"`.

**Added**

- **Embedded Login MFA: email code as a factor.** When the tenant's policy offers a registered email address, the code is emailed and entered in place. It runs on the same engine as SMS and voice codes, so a wrong or expired code stays on the screen and **Resend Code** waits 60 seconds. New public API: `EmailCodeChallengeModel`, `MfaEmailCodeChallengeScreen`, `EmailCodeChallengeMessages` (`MfaMessages.emailCodeChallenge`), `MfaFactorID.email` and `MfaScreens(emailCodeChallenge:)`.
- **Embedded Login MFA: recovery code as a factor.** When the tenant's policy offers a recovery code, it is listed last (**Recovery code**) and takes the user to the sign-in's own entry: a title, a label, a field that hides what is typed (an eye shows it) and **Continue**. Before a code is sent it is cleaned: invisible characters that come with pasted text (zero-width spaces, direction marks) and the whitespace around it are removed, while case, hyphens and inner spaces are sent as typed. A wrong code stays on the screen with its own message, which goes as soon as the field changes. Using a code replaces it, so the new one is then shown with a copy button and a note to store it somewhere safe; a brief **Copied** bubble confirms the copy, **Continue** stays off until the user ticks **I have saved this recovery code**, and then confirms the code and signs the user in (a dropped connection leaves it on screen to confirm again). On iOS and visionOS the copy stays on this device and is taken back from the pasteboard after two minutes; on macOS it is marked concealed for clipboard managers but not removed. `LoginScreenHeader` gains `subtitleLineLimit` (default `1`; `nil` wraps a long subtitle). A request that has not gone out when the user leaves is never sent; one already on its way can't be recalled. It plugs into the MFA engine without changing it. New public API: `RecoveryCodeChallengeModel`, `MfaRecoveryCodeScreen`, `RecoveryCodeChallengeMessages` (`MfaMessages.recoveryCodeChallenge`) and `MfaFactorID.recoveryCode`. See "Multi-Factor Authentication" in `EXAMPLES.md`.
- **Embedded Login MFA: authenticator app code as a factor.** When the tenant's policy asks for the code from an authenticator app, the user enters the 6-digit code in place. Nothing is sent first, because the app makes the code, so there is no **Resend Code**. It is listed after push and before a text or call, because a typed code never travels over the phone network. A wrong code stays on the screen, a dropped connection keeps it (the same code can be sent again), and too many wrong codes end the flow. Checking a code, right or wrong, replaces any text, call or emailed code sent earlier in the sign-in, so picking that phone or address afterwards sends a new code instead of showing the old one. New public API: `TotpChallengeModel`, `MfaTotpChallengeScreen`, `TotpChallengeMessages` (`MfaMessages.totpChallenge`), `MfaFactorID.totp` and `MfaScreens(totpChallenge:)`. See "Multi-Factor Authentication" in `EXAMPLES.md`.
- **Embedded Login: sign in with a password.** When the connection offers a password, `EmbeddedLoginView` signs the user in with it. No code changes are needed: the screens follow what the tenant offers. After the email or phone number, whichever of a code or a password the server lists first leads, and the other is one tap away (**Continue with a password**, or **Email me a code** / **Text me a code**). A connection that starts from a username opens a username screen and then the password screen. The password screen shows who is signing in with **Edit**, hides the password as it's typed (with a button to show it) and offers iCloud Keychain AutoFill. A wrong password stays on the screen with "Incorrect username or password. Please try again.", too many attempts show their message on the same screen, and a breached password gets a screen that says why. When the policy asks for more, the password hands over to MFA exactly as a code does. New public API: `EmbeddedLoginPreference` (`.server`, `.code`, `.password`) and `EmbeddedLoginView(connection:preference:…)`, to choose which leads instead of following the server. Password sign-in is always on, so a connection that offers both a code and a password now lists both. See "Sign in with a Password" in `EXAMPLES.md`.
- Pull requests: [\#87](https://github.com/auth0/ui-components-ios/pull/87), [\#88](https://github.com/auth0/ui-components-ios/pull/88), [\#89](https://github.com/auth0/ui-components-ios/pull/89) and [\#90](https://github.com/auth0/ui-components-ios/pull/90) ([Sudhanshu96](https://github.com/Sudhanshu96))

**Changed**

- **The multi-factor phone code screens name the end of the number.** A text-message code now reads **Sent to the phone number ending in 900** instead of **From (4\*\*)\*\*\*-\*900**, and a voice call reads **Calling your phone number ending in 900** instead of **Calling (4\*\*)\*\*\*-\*900**. Signing in with a phone number and email codes are unchanged.
- **A user whose only factor is an authenticator app no longer ends with `MfaError.noEligibleFactors`.** They now get the authenticator app's code screen. An app that handled that case in `.onMfaError` (for example to send them to Universal Login) will see it less often: it still applies when nothing is enrolled, or when the tenant asks only for factors this flow doesn't run yet. Apps that draw the MFA steps themselves (headless) now receive a `.factor` step for `.totp` with a `TotpChallengeModel`, and should handle it.
- Pull request: [\#91](https://github.com/auth0/ui-components-ios/pull/91) ([Sudhanshu96](https://github.com/Sudhanshu96))

**Fixed**

- The three-dots menu on a saved authenticator no longer disappears in dark mode: its icon now takes the theme's inverse colour. [\#92](https://github.com/auth0/ui-components-ios/pull/92) ([Sudhanshu96](https://github.com/Sudhanshu96))

## [1.0.0-beta.3](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.3) (2026-11-06)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.2...1.0.0-beta.3)

**Added**

- **Embedded Login: sign in with a phone number (SMS OTP).** When the connection offers SMS OTP, `EmbeddedLoginView` texts the one-time code and signs the user in with it. No code changes are needed: the screens follow what the tenant offers. With email and phone both offered, the first screen asks for whichever the tenant lists first, with **Continue with Phone** (or **Continue with Email**) below an **OR** divider, which opens the other method's own screen. The phone field starts on the device's country, formats numbers as they're typed where the country has a format (US for now), checks them on the device and sends them in E.164 form (a leading 0 written the local way, as in `07700 900123`, is dropped). The code screen shows the number as the server masked it. An expired texted code stays on the code screen with **Verify** disabled and **Resend Code** available at once. Codes go by text message only, and SMS isn't available as a multi-factor step yet. See "Sign in with a Phone Number" in `EXAMPLES.md`.
- **Embedded Login MFA: SMS and voice codes as factors.** When the tenant's policy asks for more and the user has a registered phone, the code is texted (**Text message**) or read out in a call (**Voice call**), whichever the phone takes, and checked in place. A phone that takes both is listed once for each. The list shows push first, then text, then voice. The phone's masked number is shown with every hidden digit as a small, top-aligned `*` in the list and on the code screen, as on the sign-in's own phone screen, including when the server hides digits with `X`. A wrong code stays on the screen with its own message, **Resend Code** sends a new one after a 60 second wait (owned by the flow, so replaced and headless screens get the same wait), and **Verify another way** returns to the list. Coming back to a phone that was just sent a code shows that code's screen again, with the rest of the wait, instead of sending another, unless a push or another code went out in between. A code that timed out stays on the screen with **Verify** off and **Resend Code** open at once; a dropped connection while checking or resending a code, or a refused resend, keeps the screen too, since the code on the phone still works. Too many wrong codes still ends the flow. Like push, both plug into the MFA engine without changing it, as one phone code factor run once per delivery. New public API: `PhoneCodeChallengeModel` (with `delivery`: `PhoneCodeDelivery.text` or `.voice`), `MfaPhoneCodeChallengeScreen`, `PhoneCodeChallengeMessages` (`MfaMessages.phoneCodeChallenge`, with `text` and `voice` branches, and `expiredCode`, `noConnection` and `tooManyRequests` for the cases above), `MfaFactorID.sms`, `MfaFactorID.voice`, `MfaScreens(phoneCodeChallenge:)`, and `AuthenticatorListModel.Row.systemImage` (an SF Symbol name; the **Voice call** row uses `phone`, a handset, until the design's own icon is added). See "Multi-Factor Authentication" in `EXAMPLES.md`.
- **New public API.** `LoginPhoneScreen` (the standalone phone entry screen; hands back an E.164 number). `LoginCodeScreen(isCodeExpired:)`, `LoginCodeField(isEnabled:)` and `LoginResendButton(isAvailableNow:)`. All new parameters have defaults, so existing call sites compile unchanged.
- Implemented login via Phone SMS OTP in Embedded flow [\#82](https://github.com/auth0/ui-components-ios/pull/82) ([Sudhanshu96](https://github.com/Sudhanshu96))
- MFA for SMS OTP and Voice OTP implemented [\#83](https://github.com/auth0/ui-components-ios/pull/83) ([Sudhanshu96](https://github.com/Sudhanshu96))

**Changed**

- Embedded Login now advertises the phone steps (`identifyPhone`, `challengePhone`) in its `authorize` capabilities, as well as Email OTP and Guardian push. Steps the sign-in and MFA both need are advertised once.
- Requests of one sign-in are sent one at a time across every MFA factor, not just within one: a push check still on its way when the user switches to SMS finishes before the code is texted.
- `LoginEmailScreen` disables **Continue** while its "Please enter a valid email address." error shows. A server error (such as "We couldn't send your code") leaves it enabled so the user can try again.
- The code screen greys out the digits, locks them and puts the keyboard away while a code is being verified.

**Fixed**

- The country list was missing when the SDK is installed with Swift Package Manager (`CountryCodes.json` wasn't bundled), so the country picker in phone enrollment was empty.

## [1.0.0-beta.2](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.2) (2026-11-03)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.1...1.0.0-beta.2)

**⚠️ Breaking** (beta)

- **`EmbeddedLoginView` no longer stores the credentials.** `onAuthenticated` now receives the `Credentials` and may throw: `{ credentials in try credentialsManager.store(credentials: credentials) }`. The SDK keeps nothing, so where the credentials go is the app's decision, and the app can no longer end up with two copies, one of them in a Keychain location it never chose. It runs once, as soon as the user is signed in and after any multi-factor step. If it throws, the user sees the "couldn't save" screen and can start again. The closure has no default, so a sign-in can't complete without the app taking the credentials. Call `clear()` before `store` when replacing an earlier session, because Auth0.swift keeps the previous session's pinned expiry until then. See "Embedded Login" in `EXAMPLES.md`.

**Added**

- **Embedded Login: multi-factor authentication (MFA).** When the tenant's policy asks for more than the email code, `EmbeddedLoginView` continues in place with MFA. Guardian push is the first factor: with several Guardian devices the user picks one from a list, and **Verify another way** returns to it. A policy that needs another factor shows the list again with **One more step**. Back cancels MFA and returns to email entry, and a push approved after that is discarded and never signs the user in. A denied, expired or ended request, too many attempts or no connection shows a screen with its own message and **Start over**. An account with no factor this flow can run shows **Verification method not available.** (`LoginAdditionalStepUnavailableScreen`), or, with `.onMfaError`, your app is told and can fall back to Universal Login. The handler answers with `MfaErrorHandling`: `.handled` when your app routes the user itself, `.notHandled` when it only observes (logging), so the screen still shows and the user is never left on a spinner with no way out.
- **A separate MFA engine.** MFA runs on its own engine whose decisions are pure logic with no UI, so the login no longer drives push itself. The engine is factor-agnostic: a factor is an id, a session, a model and screen, its own words and a transport protocol, so adding one needs no change to the engine or to the login. The login only has a small `AdditionalStep` contract ("an additional step runs here") and knows nothing about MFA. New public API: `MfaConfiguration` (`MfaMessages` words, extended per factor; `MfaScreens` with per-factor replacement; `MfaPresentation`, including `.headless(MfaStepStream)`), `MfaStep` (`.loading`, `.authenticatorList`, `.factor`, `.error`), `PushChallengeModel`, the standard screens (`MfaAuthenticatorListScreen`, `MfaPushChallengeScreen`, `MfaErrorScreen`, `MfaLoadingScreen`), the typed `MfaError`, `MfaFactorID`, `EmbeddedLoginView(connection:mfa:onAuthenticated:)` and `.onMfaError { }`. Existing `EmbeddedLoginView` call sites compile unchanged.
- **Multi-step sign-in.** Every factor a policy needs runs inside one MFA session, and the credentials go to the app once, at the end. The server decides how many steps a sign-in needs and the flow follows it, with no limit of its own; `AuthenticatorListModel.round` and `MfaFactorStep.round` number the steps.
- **A resend wait that every screen gets.** The 60 second wait before a push can be resent belongs to the flow, not to the standard button. `PushChallengeModel.resendAvailableIn` counts it down, and `resend()` does nothing until it reaches 0, so replaced and headless screens are held to the same wait.
- **Documentation.** A DocC article set for multi-factor authentication (getting started, errors, customizing, headless, multi-step, how it is structured, adding a factor), with diagrams that follow light and dark mode, and doc comments on every public MFA symbol.
- Guardian Push implement via MFA [\#76](https://github.com/auth0/ui-components-ios/pull/76) ([Sudhanshu96](https://github.com/Sudhanshu96))
- MFA Core functionality implemented making it a stand alone feature [\#79](https://github.com/auth0/ui-components-ios/pull/79) ([Sudhanshu96](https://github.com/Sudhanshu96))

**Changed**

- Embedded Login keeps the email when the user comes back to email entry: Back from code entry or MFA, **Try again**, **Start over** or **Sign in again**.
- Embedded Login now advertises only the steps it can render (Email OTP and Guardian push) in its `authorize` capabilities.
- Requires Auth0.swift `4.0.0-beta.1` or later 4.x, the first release with the push APIs.
- Error screens never show the SDK's internal codes (e.g. `too_many_attempts`); rate limits, IP blocks and consent errors get their own copy.
- The **Resend** countdowns keep time while the screen redraws, and announce the time left to VoiceOver.
- The push screen no longer names the Guardian app (customers may ship their own authenticator), says **Resend notification** instead of **Resend Code**, and has its own sentence for a device with no name.

## [1.0.0-beta.1](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.1) (2026-10-14)
[Full Changelog](https://github.com/auth0/ui-components-ios/compare/1.0.0-beta.0...1.0.0-beta.1)

**⚠️ Breaking**

> Apps that depend on `from: "1.0.0-beta.0"` will pick up this release on their next package update. To stay on Auth0.swift 2.x, pin `exact: "1.0.0-beta.0"` until you're ready to migrate.

- **Auth0.swift moves from `2.x` (GA) to `4.0.0-beta.0` (pre-release).** SPM now requires `from: "4.0.0-beta.0"`, and Carthage pins `"4.0.0-beta.0"` exactly. JWTDecode.swift moves to `4.0.0`. Apps that depend on Auth0.swift 2.x or 3.x directly must move to 4.0.0-beta.0 or later, and follow the Auth0.swift migration guides.
- **`TokenProvider` implementations** compile against the Auth0.swift 4.0 `Credentials` and `APICredentials` types. `CredentialsManager.store(...)` now throws, and `APICredentials` uses `expiresAt`. Web Auth `clearSession` is now `logout`.
- **Carthage users** must rebuild every platform slice: `carthage update --use-xcframeworks --platform iOS,macOS,visionOS`.

**Added**

- **Embedded Login (beta)** — `EmbeddedLoginView` runs a native, in-app sign-in with Email OTP (email entry, then the one-time code). It stores the credentials in the Keychain and calls `onAuthenticated`. MFA step-up isn't supported in this flow yet: a tenant that asks for a second factor during embedded sign-in gets the error screen.
- **`Router.replaceTop(with:)`** — replaces the top destination in a single path change. Use it instead of `pop()` followed by `navigate(to:)`, which `NavigationStack` can turn into a double push.
- **Skeleton shimmer loading** — Card screens (`MyAccountAuthMethodsView`, `SavedAuthenticatorsView`) now show animated, theme-aware skeleton placeholders while data loads, replacing the previous spinner. Supports light/dark mode and respects Reduce Motion.
- Embedded Login Implementation: Initial Discovery + Login via Email OTP factor [\#71](https://github.com/auth0/ui-components-ios/pull/71) ([Sudhanshu96](https://github.com/Sudhanshu96))

## [1.0.0-beta.0](https://github.com/auth0/ui-components-ios/tree/1.0.0-beta.0) (2026-06-05)

**Auth0UniversalComponents iOS — Beta Release**

**Features**

- **Passkey Management**  — Enroll and manage passkeys for your account
- **MFA factor management** - Enroll / list / remove for TOTP, Push, SMS OTP, Email OTP, Recovery Codes
- **Guardian MFA Authenticator** — Multi-factor authentication with OTP code generation and copy functionality
- **Step-up Authentication** — Prompt users for additional verification when accessing sensitive actions
- **Theming** — Customizable theming system to match your app's brand
