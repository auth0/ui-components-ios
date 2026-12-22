# Internationalisation POC: how it works, and longer text (for product sign-off)

Scope: Embedded Login, sign-up, the MFA screens, the toast and the country picker. The My Account screens have not
been converted yet.

## 1. How it works (short)

- The SDK ships its words in English only, in `Auth0UniversalComponents/Resources/Localizable.xcstrings` (295 keys,
  each with a translator comment).
- The app adds its own languages in its own string catalog and passes it to the SDK:
  `.auth0Strings(Auth0Strings(bundle: .main, table: "UniversalComponents", language: "de"))`.
- When `language` is `nil`, the screens follow the system language.
- Each word is looked up in this order: the app's table in the chosen language, then the SDK's table in that
  language, then the SDK's English, then the key itself. A missing translation never crashes; it shows English.
- Changing the value while the screens are open re-renders them in the new language, with no restart. Two embedded
  views can use two languages at once, because the SDK holds no global state.
- In code, a word is a typed key: `strings(.login.code.title)`. The keys are generated from the catalog by
  `scripts/generate-string-keys.py`. A wrong key, or a placeholder given the wrong type, does not compile.
- Public text parameters accept a `String` (the app's own words, shown as written) or one of the SDK's words
  (`Auth0Text`), so existing app code keeps compiling.
- Plurals use Foundation's rules for each language: French reads 0 as singular, Arabic has 6 forms.
- When the forced language is right-to-left (Arabic, Hebrew…), the screens lay out right-to-left. Codes and phone
  numbers stay left-to-right, as they are written.
- Tests check that every key in the sample's French, Spanish, German and Arabic tables exists in English, has the
  same placeholders, and has the plural forms its language needs. They also check that every English key is used
  in code.

### Try it

1. Run the sample app and open an Embedded Login flow.
2. Pick a language from the globe menu (System, English, Français, Español, Deutsch, العربية) while a screen is up.
3. For text even longer than German: in the scheme, go to Run › Options › App Language and choose
   **Double-Length Pseudolanguage** (leave the menu on *System*). Choose **Right-to-Left Pseudolanguage** for a
   layout check without reading Arabic.

## 2. Text length in the sample translations

| Language | Total length vs English |
|---|---|
| German | 131 % |
| French | 124 % |
| Spanish | 115 % |
| Arabic | 99 % (but taller glyphs, right-to-left) |

Short strings grow the most. A one-word button can be two to three times as long:

| Key | English | German |
|---|---|---|
| `login.field.email` | Email | E-Mail-Adresse |
| `common.edit` | Edit | Bearbeiten |
| `common.tryAgain` | Try again | Erneut versuchen |
| `mfa.authenticatorList.headers.enroll.title` | Add a way to verify it’s you | Füge eine Möglichkeit hinzu, zu bestätigen, dass du es bist |
| `signup.code.fieldLabel.email` | Email verification code | Bestätigungscode für deine E-Mail-Adresse |
| `signup.failed.title` | Sign-up couldn't be completed. | Die Registrierung konnte nicht abgeschlossen werden. |

## 3. What already copes

Titles, buttons (`LoginPrimaryButton`, `LoginTextActionButton`), inline errors, the bottom sheet's heading, and the
sign-up, passkey and code-delivery subtitles all wrap (`fixedSize(horizontal: false, vertical: true)` or no line
limit). Longer text makes these screens taller; nothing is cut off. These were built for Dynamic Type, which is the
same problem.

## 4. Places that can cut or squeeze text: options to decide

Each row lists options; **bold** is the recommendation.

| # | Where | Today | Risk with long text | Options |
|---|---|---|---|---|
| 1 | Login code screen subtitle (`LoginCodeScreen`, default `subtitleLineLimit: 1`, middle truncation) | One line | "Wir rufen +49 •••• 1234 an": the middle truncation can hide the number itself | a) **Wrap (`nil`), as sign-up does already**; b) keep one line, truncate the tail; c) shrink to fit |
| 2 | Identifier row (`LoginIdentifierRow`): email or username plus "Edit" | One line, middle truncation; "Edit" never shrinks | "Bearbeiten" is 2.5× "Edit", so less room is left for the address | a) **Keep truncating the address in the middle (the start and the domain stay readable)**; b) use a pencil icon instead of the word (same width in every language); c) put Edit on its own line at accessibility sizes only |
| 3 | Authenticator list rows (`MfaAuthenticatorListScreen`) | Title and subtitle together cut at 3 lines; the trailing action ("Set up") is fixed width, one line | A long action word ("Einrichten", "Configurer") takes the row's width, and the subtitle is cut sooner | a) **Raise the cap to 4 lines, or no cap**; b) move the action under the text when it doesn't fit (`ViewThatFits`); c) use a chevron instead of the action word |
| 4 | Toast (`ToastBehavior.maxLines = 2`) | Two lines, then cut | A two-line English notice can be three lines in German | a) **Allow 3 lines; the time on screen already grows when the message wraps**; b) keep 2 and ask for short words (translator comment); c) no cap |
| 5 | "OR" divider (`LoginMethodDivider`, `.fixedSize()`) | Never wraps | Fine in the four languages; a very long word would push the lines to nothing | a) **Leave it as it is, and keep the word to one short word (comment says so)**; b) let it wrap |
| 6 | Recovery code (`LoginCopyField`) | One line, shrinks to 50 % | It's the code, not a translated word; its label can grow | **No change needed** |
| 7 | Phone number with country code (`LoginPhoneField`) | Side by side, stacked at accessibility sizes | The localized country names are only in the picker list, which wraps | **No change needed** |
| 8 | Text in fixed-width boxes (code digits, checkbox) | Fixed width | No words in them | **No change needed** |

## 5. Right-to-left (Arabic)

Done in this POC:

- The layout direction follows the chosen language.
- The back arrow flips (`arrow.backward`).
- Leading and trailing alignment is used everywhere, so text and rows mirror.
- The code boxes, the phone number and the dial codes stay left to right.

To check with product or design:

- The brand logo and icons: should they mirror? SF Symbols decide for themselves. The SDK's own icons
  (`chevron`, the factor icons) are images; a directional one needs "Preserve Vector Data / Mirror" in the asset
  catalog.
- Masked values such as "+1 •••-•••-4567" and email addresses inside an Arabic sentence. Foundation keeps them
  readable, but whether a placeholder needs an explicit left-to-right mark is a design call.
- Arabic and Hebrew glyphs are taller, and lines need more height. The theme's line heights may need a per-language
  value.

## 6. Proposed rules for whoever writes the English words

1. Every key has a translator comment that says where the text appears and, for a button, that it is a button.
2. Don't build a sentence from pieces. Use one key with placeholders (`%1$@`, `%2$lld`), so a language can reorder
   them.
3. Plurals go through a plural entry, never through `count == 1 ? … : …`.
4. A layout must not depend on the English length: wrap by default. A line limit is an exception that needs a
   reason, and it is listed in section 4.
5. Don't change case in code (`lowercased()` breaks German nouns). Let each language write its own case.
