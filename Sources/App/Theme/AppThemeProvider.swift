import SwiftUI
import Domain

// MARK: - App Theme Provider Protocol

/// Protocol defining what a theme must provide.
/// All themes implement this protocol to ensure consistent styling across the app.
///
/// ## Design Principles
/// - **Protocol-Based**: Follows the same pattern as `ProviderSettingsRepository`
/// - **Pluggable**: New themes can be added by implementing this protocol
/// - **Type-Safe**: Compiler ensures all required properties are implemented
/// - **Composable**: Themes can inherit from base implementations
///
/// ## Usage
/// ```swift
/// @Environment(\.appTheme) var theme
///
/// Text("Hello")
///     .foregroundStyle(theme.textPrimary)
///     .font(theme.font(size: 14))
/// ```
public protocol AppThemeProvider {
    // MARK: - Identity

    /// Unique identifier for the theme (e.g., "dark", "light", "cli", "christmas")
    var id: String { get }

    /// Display name shown in settings (e.g., "Dark", "Light", "CLI", "Christmas")
    var displayName: String { get }

    /// SF Symbol icon name for the theme picker
    var icon: String { get }

    /// Optional subtitle shown below the display name (e.g., "Terminal", "Festive")
    var subtitle: String? { get }

    /// SF Symbol icon for the menu bar. If nil, uses status-based icons.
    var statusBarIconName: String? { get }

    // MARK: - Background

    /// Main background gradient for the app
    var backgroundGradient: LinearGradient { get }

    /// Whether to show animated background orbs
    var showBackgroundOrbs: Bool { get }

    /// Optional overlay view (e.g., snowfall for Christmas theme)
    @MainActor var overlayView: AnyView? { get }

    // MARK: - Cards & Glass

    /// Card background gradient
    var cardGradient: LinearGradient { get }

    /// Glass effect background color
    var glassBackground: Color { get }

    /// Glass effect border color
    var glassBorder: Color { get }

    /// Glass effect highlight color (top edge shine)
    var glassHighlight: Color { get }

    /// Corner radius for cards and buttons
    var cardCornerRadius: CGFloat { get }

    /// Corner radius for pills and small elements
    var pillCornerRadius: CGFloat { get }

    // MARK: - Typography

    /// Primary text color (titles, main content)
    var textPrimary: Color { get }

    /// Secondary text color (subtitles, labels)
    var textSecondary: Color { get }

    /// Tertiary text color (hints, timestamps)
    var textTertiary: Color { get }

    /// Font design (default, rounded, monospaced, serif)
    var fontDesign: Font.Design { get }

    /// Font design for big numbers when the theme has no display font.
    /// fork: lets a theme keep a terminal face for numerals while its words
    /// read in a text face.
    var numberFontDesign: Font.Design { get }

    /// Custom font family name (e.g., "IBM Plex Mono"). When set, views use this instead of system font.
    var customFontName: String? { get }

    // MARK: - Status Colors

    /// Healthy: enough left. Where the levels start is `StatusLevels`' to say
    var statusHealthy: Color { get }

    /// Warning: getting low
    var statusWarning: Color { get }

    /// Critical: almost out
    var statusCritical: Color { get }

    /// Depleted: nothing left
    var statusDepleted: Color { get }

    // MARK: - Accents

    /// Primary accent color
    var accentPrimary: Color { get }

    /// Secondary accent color
    var accentSecondary: Color { get }

    /// Accent gradient for buttons and highlights
    var accentGradient: LinearGradient { get }

    /// Pill gradient for provider pills
    var pillGradient: LinearGradient { get }

    /// Share button gradient
    var shareGradient: LinearGradient { get }

    // MARK: - Interactive States

    /// Hover overlay color
    var hoverOverlay: Color { get }

    /// Pressed overlay color
    var pressedOverlay: Color { get }

    // MARK: - Progress Bar

    /// Progress bar track color
    var progressTrack: Color { get }

    // MARK: - Outlines, Shadows, Numbers

    /// How thick a card's, pill's or button's outline is — 1 for the glass
    /// themes, thicker for an outlined, printed look.
    var cardBorderWidth: CGFloat { get }

    /// A shadow under cards, pills and buttons — `nil` for none.
    var cardShadow: ThemeShadow? { get }

    /// The font for big numbers — percentages, totals, today's values;
    /// `nil` is the system font, bold, in `fontDesign`.
    var displayFontName: String? { get }

    /// How large the display font prints against the size asked for: below
    /// 1 for a wide face, like a pixel font, so a number fits its card.
    var displayFontScale: CGFloat { get }

    /// Text drawn on a status colour (a badge), readable on all four.
    var textOnStatus: Color { get }

    /// How a quota's bar is drawn: one bar, or a row of blocks.
    var progressStyle: ProgressStyle { get }

    /// What a status badge says. The plain words unless the theme has its own.
    func statusWord(for status: QuotaStatus) -> String

    /// The font of a status badge's words.
    func badgeFont(size: CGFloat) -> Font

    /// The line under ay-bar's name in the popover header; `nil` for the
    /// default "AI Usage Monitor".
    var tagline: String? { get }

    /// The name of this theme's own text style ("Pixel") when the person may
    /// choose it or Classic; `nil` when there's nothing to choose.
    var textStyleName: String? { get }

    /// This theme printing its words in `style`.
    func styled(_ style: ThemeTextStyle) -> any AppThemeProvider

    /// The corners of buttons, pickers and toggles: `nil` for round ones
    /// (capsules and circles), else rounded rectangles of this radius.
    var controlCornerRadius: CGFloat? { get }

    /// The floor drawn along the popover's bottom edge, which the action bar
    /// stands on; 0 for none.
    var groundHeight: CGFloat { get }

    /// What heads the popover.
    var headerStyle: HeaderStyle { get }

    /// The runner on the floor, in its own lane; `nil` for none.
    var runner: GroundRunner? { get }

    /// This theme with its runner on the floor, or taken off it.
    func walking(_ shown: Bool) -> any AppThemeProvider

    /// Whether a badge for `status` blinks to catch the eye.
    func blinks(_ status: QuotaStatus) -> Bool

    /// Text on an accent fill: the selected tab.
    var textOnAccent: Color { get }

    /// A badge's corners: `nil` for the theme's usual (a pill when outlined).
    var badgeCornerRadius: CGFloat? { get }

    /// The size of the rivets in a card's four corners; `nil` for none.
    var cardRivetSize: CGFloat? { get }

    // MARK: - Computed Helpers

    /// Returns the appropriate status color for a given quota status
    func statusColor(for status: QuotaStatus) -> Color

    /// The status colour of menu-bar text — on the system's light or dark
    /// strip, which the theme doesn't paint. Defaults to `statusColor(for:)`.
    func menuBarStatusColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color

    /// The fill of a quota's bar for its status
    func progressGradient(for status: QuotaStatus) -> LinearGradient

    // MARK: - Surfaces and controls
    //
    // Each has a default made from the colours above, so a theme written
    // before them, imported ones included, needs none of its own.

    /// The appearance the theme is drawn for; `nil` leaves it to the caller
    var appearance: ColorScheme? { get }

    /// The line round the popover; `nil` for none
    var windowOutline: Color? { get }

    /// One step lighter than a card: hovered rows, quiet buttons, the
    /// selected segment, a skeleton while loading
    var raised: Color { get }

    /// Behind fields and segmented controls that sit on a card
    var well: Color { get }

    /// The Settings sidebar
    var sidebarBackground: Color { get }

    /// The part of a block bar that is used up
    var blockEmpty: Color { get }

    /// The fill of the selected provider tab, and the text on it
    var selectedFill: Color { get }
    var textOnSelected: Color { get }

    /// The small dot beside something that works
    var dotHealthy: Color { get }

    /// Something is broken, such as a login: never used for a low quota
    var errorColor: Color { get }

    /// A raised surface under the pointer: buttons, rows and tiles that are
    /// `raised` at rest
    var hoverFill: Color { get }

    /// A status written in words, on a card or the window. A theme whose
    /// status colour is too pale to read there gives a darker one, or ink
    func statusWords(for status: QuotaStatus) -> Color

    /// The bar of a quota with enough left, where a theme draws it in
    /// another colour than healthy text
    var healthyBar: Color { get }

    /// The usage charts' colours, one a model, cycled past the last
    var modelColors: [Color] { get }

    /// A switch: its track and knob, on and off
    var switchOn: Color { get }
    var switchOnKnob: Color { get }
    var switchOff: Color { get }
    var switchOffKnob: Color { get }
}

// MARK: - Default Implementations

public extension AppThemeProvider {
    /// Default subtitle is nil
    var subtitle: String? { nil }

    /// Default status bar icon is nil (uses status-based icons)
    var statusBarIconName: String? { nil }

    /// Default custom font is nil (uses system font with fontDesign)
    var customFontName: String? { nil }

    /// Default overlay is nil
    @MainActor var overlayView: AnyView? { nil }

    var cardBorderWidth: CGFloat { 1 }
    var cardShadow: ThemeShadow? { nil }

    /// A printed, outlined theme (Pop): opaque paper instead of glass, ink
    /// outlines, inked selections and switches.
    var isOutlined: Bool { cardBorderWidth > 1 }
    var numberFontDesign: Font.Design { fontDesign }
    var displayFontName: String? { nil }
    var displayFontScale: CGFloat { 1 }
    var textOnStatus: Color { .white }
    var progressStyle: ProgressStyle { .bar }
    func statusWord(for status: QuotaStatus) -> String { status.badgeText }
    func badgeFont(size: CGFloat) -> Font { AppTheme.captionFont(size: size) }
    var tagline: String? { nil }
    var textStyleName: String? { nil }
    func styled(_ style: ThemeTextStyle) -> any AppThemeProvider { self }
    var controlCornerRadius: CGFloat? { nil }
    var groundHeight: CGFloat { 0 }
    var headerStyle: HeaderStyle { .standard }
    var runner: GroundRunner? { nil }
    func walking(_ shown: Bool) -> any AppThemeProvider { self }
    func blinks(_ status: QuotaStatus) -> Bool { false }
    var textOnAccent: Color { .white }
    var badgeCornerRadius: CGFloat? { nil }
    var cardRivetSize: CGFloat? { nil }

    /// The shape of a button, picker or toggle: a capsule (a circle when
    /// square-framed) unless the theme squares its controls off.
    var controlShape: AnyShape {
        guard let controlCornerRadius else { return AnyShape(Capsule()) }
        return AnyShape(RoundedRectangle(cornerRadius: controlCornerRadius))
    }

    /// The font for a big number in this theme — the display font, else the
    /// system font at `weight` in `fontDesign`.
    func displayFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        if let displayFontName { return .custom(displayFontName, size: size * displayFontScale) }
        return .system(size: size, weight: weight, design: numberFontDesign)
    }

    /// Default status color mapping
    func statusColor(for status: QuotaStatus) -> Color {
        switch status {
        case .healthy: statusHealthy
        case .warning: statusWarning
        case .critical: statusCritical
        case .depleted: statusDepleted
        }
    }

    func menuBarStatusColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color {
        statusColor(for: status)
    }

    /// The default bar: a blend that ends in the status colour
    func progressGradient(for status: QuotaStatus) -> LinearGradient {
        let colors: [Color] = switch status {
        case .healthy: [accentSecondary, statusHealthy]
        case .warning: [statusWarning, accentPrimary]
        case .critical, .depleted: [statusCritical, statusDepleted]
        }
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }

    /// The colour of a quota's bar: `statusColor`, but for a theme with a
    /// healthy bar of its own
    func barColor(for status: QuotaStatus) -> Color {
        status == .healthy ? healthyBar : statusColor(for: status)
    }

    /// A bar in one flat colour
    func flat(_ color: Color) -> LinearGradient {
        LinearGradient(colors: [color, color], startPoint: .leading, endPoint: .trailing)
    }

    var appearance: ColorScheme? { nil }
    var windowOutline: Color? { nil }
    var raised: Color { glassBackground }
    var well: Color { progressTrack.opacity(0.5) }
    var sidebarBackground: Color { isOutlined ? progressTrack.opacity(0.45) : .black.opacity(0.15) }
    var blockEmpty: Color { progressTrack }
    var selectedFill: Color { accentPrimary }
    var textOnSelected: Color { textOnAccent }
    var dotHealthy: Color { statusHealthy }
    var errorColor: Color { statusCritical }
    var hoverFill: Color { raised.mix(with: textPrimary, by: 0.08) }
    func statusWords(for status: QuotaStatus) -> Color { isOutlined ? textPrimary : statusColor(for: status) }
    var healthyBar: Color { statusHealthy }
    var modelColors: [Color] { ModelColors.palette }
    var switchOn: Color { isOutlined ? statusHealthy : accentPrimary }
    var switchOnKnob: Color { isOutlined ? glassBackground : .white }
    var switchOff: Color { progressTrack }
    var switchOffKnob: Color { isOutlined ? glassBackground : .white }
}

// MARK: - Text Style

/// How a theme with its own text face prints words.
public enum ThemeTextStyle: String, CaseIterable, Identifiable, Sendable {
    /// The theme's face on every word.
    case themed
    /// The theme's look in normal fonts: none of the faces it bundles.
    case classic

    public var id: String { rawValue }
}

// MARK: - Header Style

/// What heads the popover.
public enum HeaderStyle: Equatable, Sendable {
    /// ay-bar's name and the status pill.
    case standard
    /// A game's score line above the name, and a ? block in place of the
    /// status pill (whose word moves into the score line). The ? block
    /// refreshes, as the action bar's Refresh button still does.
    case scoreLine
}

// MARK: - Progress Style

/// How a theme draws a quota's bar.
public enum ProgressStyle: Equatable, Sendable {
    /// One continuous bar.
    case bar
    /// A row of this many blocks, each one filled or empty.
    case blocks(Int)
}

// MARK: - Theme Font Helper

public extension AppThemeProvider {
    /// Returns the appropriate font for this theme — custom font if set, otherwise system font with fontDesign.
    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        if let name = customFontName {
            let suffix: String = switch weight {
            case .bold, .heavy, .black: "-Bold"
            case .semibold: "-SemiBold"
            case .medium: "-Medium"
            case .light, .ultraLight, .thin: "-Light"
            default: "-Regular"
            }
            return .custom("\(name)\(suffix)", size: size)
        }
        return .system(size: size, weight: weight, design: fontDesign).monospacedDigit()
    }
}

// MARK: - Base Theme

/// Base theme providing common defaults that other themes can inherit from.
/// This reduces duplication across theme implementations.
public struct BaseTheme {
    // Common status colors
    public static let defaultStatusHealthy = Color(red: 0.35, green: 0.92, blue: 0.68)
    public static let defaultStatusWarning = Color(red: 0.98, green: 0.72, blue: 0.35)
    public static let defaultStatusCritical = Color(red: 0.98, green: 0.42, blue: 0.52)
    public static let defaultStatusDepleted = Color(red: 0.85, green: 0.25, blue: 0.35)

    // Common accent colors
    public static let coralAccent = Color(red: 0.98, green: 0.55, blue: 0.45)
    public static let tealBright = Color(red: 0.35, green: 0.85, blue: 0.78)
    public static let goldenGlow = Color(red: 0.98, green: 0.78, blue: 0.35)

    // Purple palette
    public static let purpleDeep = Color(red: 0.38, green: 0.22, blue: 0.72)
    public static let purpleVibrant = Color(red: 0.55, green: 0.32, blue: 0.85)
    public static let pinkHot = Color(red: 0.85, green: 0.35, blue: 0.65)
    public static let magentaSoft = Color(red: 0.78, green: 0.42, blue: 0.75)
}

// MARK: - Theme Shadow

/// A shadow a theme puts under its cards: offset, colour, softness. A hard
/// printed shadow is `radius: 0`.
public struct ThemeShadow: Sendable, Equatable {
    public let color: Color
    public let radius: CGFloat
    public let x: CGFloat
    public let y: CGFloat

    public init(color: Color, radius: CGFloat = 0, x: CGFloat, y: CGFloat) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
    }
}

public extension View {
    /// The theme's card shadow, when it has one.
    @ViewBuilder
    func themeShadow(_ theme: any AppThemeProvider, scale: CGFloat = 1) -> some View {
        if let shadow = theme.cardShadow {
            self.shadow(color: shadow.color, radius: shadow.radius, x: shadow.x * scale, y: shadow.y * scale)
        } else {
            self
        }
    }
}

