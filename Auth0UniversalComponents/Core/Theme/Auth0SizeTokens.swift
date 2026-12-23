import CoreGraphics

// MARK: - Protocol

/// A contract that defines fixed component dimensions used by Auth0 UI Components.
///
/// Override this protocol to adjust component sizes — for example, to produce
/// larger touch targets on tvOS or an accessibility-first layout:
///
/// ```swift
/// struct LargeSizes: Auth0SizeTokens {
///     var buttonHeight: CGFloat { 56 }
///     var inputHeight: CGFloat { 68 }
///     var size2xlDimen: CGFloat { 52 }
///     var size3xlDimen: CGFloat { 60 }
///     var containerSizeLargeDimen: CGFloat { 56 }
///     var iconSmall: CGFloat { 20 }
///     var iconMedium: CGFloat { 28 }
///     var iconLarge: CGFloat { 32 }
/// }
/// ```
public protocol Auth0SizeTokens: Sendable {

    /// Height of all primary and secondary action buttons.
    var buttonHeight: CGFloat { get }

    /// Height of text and phone-number input fields.
    var inputHeight: CGFloat { get }

    /// 2XL dimension — width of a single character-input cell (OTP, PIN, or any digit-by-digit entry).
    var size2xlDimen: CGFloat { get }

    /// 3XL dimension — height of a single character-input cell (OTP, PIN, or any digit-by-digit entry).
    var size3xlDimen: CGFloat { get }

    /// Large container height — height of a read-only code display container (recovery codes, TOTP secrets, etc.).
    var containerSizeLargeDimen: CGFloat { get }

    /// Side length for small icons (chevrons, info indicators, checkmarks).
    var iconSmall: CGFloat { get }

    /// Side length for standard icons (authentication-method images).
    var iconMedium: CGFloat { get }

    /// Side length for large icons (three-dots menu button).
    var iconLarge: CGFloat { get }

    /// The smallest side of anything the user taps, and the height of the Embedded Login buttons and its top bar.
    var tapTarget: CGFloat { get }

    /// Height of the brand logo on the entry screens.
    var logoHeight: CGFloat { get }

    /// Side length of the symbol on a status screen (signed in, nothing to sign in with).
    var statusIcon: CGFloat { get }

    /// Side length of the arrow in the Embedded Login top bar.
    var navigationIcon: CGFloat { get }

    /// Width of a hairline: the outline of a field, a button, a card.
    var borderWidth: CGFloat { get }

    /// Width of an emphasised outline: the choice the user has made among several.
    var borderWidthStrong: CGFloat { get }

    /// Width of the ring around a focused field.
    var focusRingWidth: CGFloat { get }

    /// Width of the ring around an invalid field.
    var errorRingWidth: CGFloat { get }

    /// Height of a one-line toast. A longer message grows it.
    var toastMinHeight: CGFloat { get }

    /// Widest a toast gets, so it doesn't stretch across an iPad or a Mac window.
    var toastMaxWidth: CGFloat { get }

    /// Side length of the circle behind a bottom sheet's close button. Its touch target is `tapTarget`.
    var bottomSheetCloseCircle: CGFloat { get }

    /// The shortest a bottom sheet gets, so a one-line sheet still reads as a sheet.
    var bottomSheetMinHeight: CGFloat { get }

    /// The narrowest a bottom sheet gets where it is a window (macOS), since there is no screen edge to fill.
    var bottomSheetMinWidth: CGFloat { get }

    /// Side length of a QR code, such as the one that sets up an authenticator app.
    var qrCode: CGFloat { get }
}

/// Sizes added after the first release. A conforming type written before them gets Auth0's.
public extension Auth0SizeTokens {
    var toastMinHeight: CGFloat { 56 }
    var toastMaxWidth: CGFloat { 370 }
    var tapTarget: CGFloat { 44 }
    var bottomSheetCloseCircle: CGFloat { 40 }
    var bottomSheetMinHeight: CGFloat { 220 }
    var bottomSheetMinWidth: CGFloat { 380 }
    var qrCode: CGFloat { 150 }
    var logoHeight: CGFloat { 40 }
    var statusIcon: CGFloat { 44 }
    var navigationIcon: CGFloat { 20 }
    var borderWidth: CGFloat { 1 }
    var borderWidthStrong: CGFloat { 2 }
    var focusRingWidth: CGFloat { 3 }
    var errorRingWidth: CGFloat { 4 }
}

// MARK: - Default Implementation

/// The built-in Auth0 component-size scale.
///
/// All tokens default to Auth0's standard dimensions.
/// Pass a value to the initialiser to override individual sizes.
public struct DefaultAuth0SizeTokens: Auth0SizeTokens {

    public var buttonHeight: CGFloat
    public var inputHeight: CGFloat
    public var size2xlDimen: CGFloat
    public var size3xlDimen: CGFloat
    public var containerSizeLargeDimen: CGFloat
    public var iconSmall: CGFloat
    public var iconMedium: CGFloat
    public var iconLarge: CGFloat
    public var tapTarget: CGFloat
    public var logoHeight: CGFloat
    public var statusIcon: CGFloat
    public var navigationIcon: CGFloat
    public var borderWidth: CGFloat
    public var borderWidthStrong: CGFloat
    public var focusRingWidth: CGFloat
    public var errorRingWidth: CGFloat
    public var toastMinHeight: CGFloat
    public var toastMaxWidth: CGFloat
    public var bottomSheetCloseCircle: CGFloat
    public var bottomSheetMinHeight: CGFloat
    public var bottomSheetMinWidth: CGFloat
    public var qrCode: CGFloat

    /// Creates the default Auth0 size scale with optional per-token overrides.
    ///
    /// - Parameters:
    ///   - buttonHeight: Default `48`.
    ///   - inputHeight: Default `60`.
    ///   - size2xlDimen: Default `48`. Width of a single character-input cell.
    ///   - size3xlDimen: Default `56`. Height of a single character-input cell.
    ///   - containerSizeLargeDimen: Default `52`. Height of a read-only code display container.
    ///   - iconSmall: Default `16`.
    ///   - iconMedium: Default `24`.
    ///   - iconLarge: Default `28`.
    ///   - tapTarget: Default `44`.
    ///   - logoHeight: Default `40`.
    ///   - statusIcon: Default `44`.
    ///   - navigationIcon: Default `20`.
    ///   - borderWidth: Default `1`.
    ///   - borderWidthStrong: Default `2`.
    ///   - focusRingWidth: Default `3`.
    ///   - errorRingWidth: Default `4`.
    ///   - toastMinHeight: Default `56`.
    ///   - toastMaxWidth: Default `370`.
    ///   - bottomSheetCloseCircle: Default `40`. The circle behind a bottom sheet's close button.
    ///   - bottomSheetMinHeight: Default `220`. The shortest a bottom sheet gets.
    ///   - bottomSheetMinWidth: Default `380`. The narrowest a bottom sheet gets where it is a window (macOS).
    ///   - qrCode: Default `150`. The side of a QR code.
    public init(
        buttonHeight: CGFloat = 48,
        inputHeight: CGFloat = 60,
        size2xlDimen: CGFloat = 48,
        size3xlDimen: CGFloat = 56,
        containerSizeLargeDimen: CGFloat = 52,
        iconSmall: CGFloat = 16,
        iconMedium: CGFloat = 24,
        iconLarge: CGFloat = 28,
        tapTarget: CGFloat = 44,
        logoHeight: CGFloat = 40,
        statusIcon: CGFloat = 44,
        navigationIcon: CGFloat = 20,
        borderWidth: CGFloat = 1,
        borderWidthStrong: CGFloat = 2,
        focusRingWidth: CGFloat = 3,
        errorRingWidth: CGFloat = 4,
        toastMinHeight: CGFloat = 56,
        toastMaxWidth: CGFloat = 370,
        bottomSheetCloseCircle: CGFloat = 40,
        bottomSheetMinHeight: CGFloat = 220,
        bottomSheetMinWidth: CGFloat = 380,
        qrCode: CGFloat = 150
    ) {
        self.buttonHeight = buttonHeight
        self.inputHeight = inputHeight
        self.size2xlDimen = size2xlDimen
        self.size3xlDimen = size3xlDimen
        self.containerSizeLargeDimen = containerSizeLargeDimen
        self.iconSmall = iconSmall
        self.iconMedium = iconMedium
        self.iconLarge = iconLarge
        self.tapTarget = tapTarget
        self.logoHeight = logoHeight
        self.statusIcon = statusIcon
        self.navigationIcon = navigationIcon
        self.borderWidth = borderWidth
        self.borderWidthStrong = borderWidthStrong
        self.focusRingWidth = focusRingWidth
        self.errorRingWidth = errorRingWidth
        self.toastMinHeight = toastMinHeight
        self.toastMaxWidth = toastMaxWidth
        self.bottomSheetCloseCircle = bottomSheetCloseCircle
        self.bottomSheetMinHeight = bottomSheetMinHeight
        self.bottomSheetMinWidth = bottomSheetMinWidth
        self.qrCode = qrCode
    }
}
