// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain

/// The flat dark look: one background, cards one step lighter, bars made of
/// blocks. A theme is a palette, so a new one is a new set of colours.
public struct BlockTheme: AppThemeProvider, Sendable {
    /// The colours that differ between the block themes. Amber and red have
    /// the same meaning in all of them and are not here.
    public struct Palette: Sendable {
        public let window: Color
        public let sidebar: Color
        public let card: Color
        public let raised: Color
        public let border: Color
        public let switchOff: Color
        public let text: Color
        public let text2: Color
        public let text3: Color
        /// Outline, main button and selected sidebar row
        public let accent: Color
        /// Text on the accent and on a filled white control
        public let ink: Color
        /// Almost out and empty
        public let critical: Color
        /// The bar of a quota with enough left; the text colour unless set
        public let healthyBar: Color
        /// The dot of an account nobody reads; the quiet text colour unless set
        public let pausedDot: Color
        /// Whether a low quota's number is amber in the menu bar as it is in
        /// the popover; orange unless set
        public let hasAmberNumbers: Bool
        /// The mark under a bar that says how far the window is; in the pace's
        /// own colours unless set
        public let paceMark: Color?
        /// The usage charts' colours, the largest model's first
        public let models: [Color]

        public init(window: Color, sidebar: Color, card: Color, raised: Color, border: Color, switchOff: Color,
                    text: Color, text2: Color, text3: Color, accent: Color, ink: Color, critical: Color,
                    healthyBar: Color? = nil, pausedDot: Color? = nil, hasAmberNumbers: Bool = false,
                    paceMark: Color? = nil, models: [Color]) {
            self.window = window
            self.sidebar = sidebar
            self.card = card
            self.raised = raised
            self.border = border
            self.switchOff = switchOff
            self.text = text
            self.text2 = text2
            self.text3 = text3
            self.accent = accent
            self.ink = ink
            self.critical = critical
            self.healthyBar = healthyBar ?? text
            self.pausedDot = pausedDot ?? text3
            self.hasAmberNumbers = hasAmberNumbers
            self.paceMark = paceMark
            self.models = models
        }
    }

    public static let orange = Color(hex: 0xFF6A45)
    /// Orange on a light menu bar, where the brand orange is too pale to read
    public static let orangeOnLight = Color(hex: 0xC93C14)
    public static let amber = Color(hex: 0xF3BB62)
    /// Amber on a light menu bar, where the popover's is too pale to read
    public static let amberOnLight = Color(hex: 0x8A5A00)
    public static let red = Color(hex: 0xFF7A8A)
    public static let green = Color(hex: 0x8AD9AE)

    public let id: String
    public let displayName: String
    public let icon: String
    public let subtitle: String?
    public let palette: Palette

    public init(id: String, displayName: String, icon: String, subtitle: String, palette: Palette) {
        self.id = id
        self.displayName = displayName
        self.icon = icon
        self.subtitle = subtitle
        self.palette = palette
    }

    // MARK: - Background and cards

    public var backgroundGradient: LinearGradient { flat(palette.window) }
    public var showBackgroundOrbs: Bool { false }
    public var cardGradient: LinearGradient { flat(palette.card) }
    public var glassBackground: Color { palette.card }
    public var glassBorder: Color { palette.border }
    public var glassHighlight: Color { palette.raised }
    public var cardCornerRadius: CGFloat { AySize.cardRadius }
    public var pillCornerRadius: CGFloat { 6 }

    // MARK: - Text

    public var textPrimary: Color { palette.text }
    public var textSecondary: Color { palette.text2 }
    public var textTertiary: Color { palette.text3 }
    public var fontDesign: Font.Design { .default }
    public var numberFontDesign: Font.Design { .monospaced }

    // MARK: - Status

    /// Healthy is the text colour: only a quota that needs attention is coloured
    public var statusHealthy: Color { palette.text }
    public var statusWarning: Color { Self.amber }
    public var statusCritical: Color { palette.critical }
    public var statusDepleted: Color { palette.critical }
    public var textOnStatus: Color { palette.ink }
    public var dotHealthy: Color { Self.green }
    public var pausedDot: Color { palette.pausedDot }
    public var errorColor: Color { Self.red }
    public var hoverFill: Color { palette.border }
    public var healthyBar: Color { palette.healthyBar }
    public var paceMark: Color? { palette.paceMark }
    public var modelColors: [Color] { palette.models }

    public func progressGradient(for status: QuotaStatus) -> LinearGradient { flat(barColor(for: status)) }

    public func menuBarStatusColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color {
        if status == .warning, palette.hasAmberNumbers { return darkMenuBar ? Self.amber : Self.amberOnLight }
        return menuBarBlockColor(for: status, darkMenuBar: darkMenuBar)
    }

    public func menuBarBlockColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color {
        switch status {
        case .healthy: darkMenuBar ? .white : Color(hex: 0x17120F)
        case .warning, .critical, .depleted: darkMenuBar ? Self.orange : Self.orangeOnLight
        }
    }

    // MARK: - Accent and controls

    public var accentPrimary: Color { palette.accent }
    public var accentSecondary: Color { palette.accent }
    public var accentGradient: LinearGradient { flat(palette.accent) }
    public var pillGradient: LinearGradient { flat(palette.raised) }
    public var shareGradient: LinearGradient { flat(palette.accent) }
    public var textOnAccent: Color { palette.ink }
    public var hoverOverlay: Color { palette.raised }
    public var pressedOverlay: Color { palette.border }
    public var controlCornerRadius: CGFloat? { 6 }
    public var badgeCornerRadius: CGFloat? { 4 }
    public var progressTrack: Color { palette.border }

    public var appearance: ColorScheme? { .dark }
    public var windowOutline: Color? { palette.accent }
    public var raised: Color { palette.raised }
    public var well: Color { palette.window }
    public var sidebarBackground: Color { palette.sidebar }
    public var selectedFill: Color { palette.text }
    public var textOnSelected: Color { palette.ink }
    public var switchOn: Color { palette.text }
    public var switchOnKnob: Color { palette.ink }
    public var switchOff: Color { palette.switchOff }
    public var switchOffKnob: Color { palette.text2 }
}

public extension BlockTheme {
    /// Black, white and orange: the theme of anyone who never picked one
    static let ay = BlockTheme(
        id: ThemeRegistry.defaultThemeId, displayName: "Ay", icon: "square.grid.2x2.fill",
        subtitle: "Black, white and orange",
        palette: Palette(window: Color(hex: 0x0C0908), sidebar: Color(hex: 0x120D0B), card: Color(hex: 0x1A1310),
                         raised: Color(hex: 0x2E221D), border: Color(hex: 0x3A2C26), switchOff: Color(hex: 0x4A3A33),
                         text: Color(hex: 0xF7EFEB), text2: Color(hex: 0xC7B8B1), text3: Color(hex: 0xA99A92),
                         accent: orange, ink: Color(hex: 0x17120F), critical: orange, pausedDot: Color(hex: 0x85786F), hasAmberNumbers: true,
                         paceMark: Color(hex: 0xA99A92),
                         models: [0xF7EFEB, 0xB9927F, 0x7A5546, 0xFF6A45, 0xE3C9A8, 0x6F8A8C, 0xFFB39E, 0x5E4A6B].map(Color.init(hex:))))
}

public extension Color {
    /// An sRGB colour as designers write it: `Color(hex: 0xFF6A45)`
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
