import SwiftUI
import Domain

/// Forwards everything to `base` except the four status colors, which come
/// from `policy`. Built only by `ThemeRegistry.resolveTheme`.
///
/// `statusColor(for:)` and `progressGradient(for:)` are intentionally left
/// to the protocol defaults so they derive from the overridden colors; a
/// theme with its own `progressGradient` (CLI) loses it while overrides are
/// active.
struct StatusColorOverridingTheme: AppThemeProvider {
    let base: any AppThemeProvider
    let policy: StatusColorPolicy
    let palette: ColorAppearance

    // MARK: Identity

    var id: String { base.id }
    var displayName: String { base.displayName }
    var icon: String { base.icon }
    var subtitle: String? { base.subtitle }
    var statusBarIconName: String? { base.statusBarIconName }

    // MARK: Background

    var backgroundGradient: LinearGradient { base.backgroundGradient }
    var showBackgroundOrbs: Bool { base.showBackgroundOrbs }

    // MARK: Cards & Glass

    var cardGradient: LinearGradient { base.cardGradient }
    var glassBackground: Color { base.glassBackground }
    var glassBorder: Color { base.glassBorder }
    var glassHighlight: Color { base.glassHighlight }
    var cardCornerRadius: CGFloat { base.cardCornerRadius }
    var pillCornerRadius: CGFloat { base.pillCornerRadius }

    // MARK: Typography

    var textPrimary: Color { base.textPrimary }
    var textSecondary: Color { base.textSecondary }
    var textTertiary: Color { base.textTertiary }
    var fontDesign: Font.Design { base.fontDesign }
    var numberFontDesign: Font.Design { base.numberFontDesign }
    var textOnStatus: Color { base.textOnStatus }
    var tagline: String? { base.tagline }
    var controlCornerRadius: CGFloat? { base.controlCornerRadius }
    var textOnAccent: Color { base.textOnAccent }
    var badgeCornerRadius: CGFloat? { base.badgeCornerRadius }

    // MARK: Surfaces and controls

    var appearance: ColorScheme? { base.appearance }
    var windowOutline: Color? { base.windowOutline }
    var raised: Color { base.raised }
    var well: Color { base.well }
    var sidebarBackground: Color { base.sidebarBackground }
    var blockEmpty: Color { base.blockEmpty }
    var pausedDot: Color { base.pausedDot }
    var selectedFill: Color { base.selectedFill }
    var textOnSelected: Color { base.textOnSelected }
    /// Follows a healthy colour the person chose
    var dotHealthy: Color { resolved(.healthy) ?? base.dotHealthy }
    var errorColor: Color { base.errorColor }
    var hoverFill: Color { base.hoverFill }
    func statusWords(for status: QuotaStatus) -> Color { resolved(status) ?? base.statusWords(for: status) }
    var healthyBar: Color { resolved(.healthy) ?? base.healthyBar }
    var paceMark: Color? { base.paceMark }
    var modelColors: [Color] { base.modelColors }
    var switchOn: Color { base.switchOn }
    var switchOnKnob: Color { base.switchOnKnob }
    var switchOff: Color { base.switchOff }
    var switchOffKnob: Color { base.switchOffKnob }

    // MARK: Status Colors

    var statusHealthy: Color { resolved(.healthy) ?? base.statusHealthy }
    var statusWarning: Color { resolved(.warning) ?? base.statusWarning }
    var statusCritical: Color { resolved(.critical) ?? base.statusCritical }
    var statusDepleted: Color { resolved(.depleted) ?? base.statusDepleted }

    /// A colour the person chose wins in the menu bar too; otherwise the
    /// theme's own menu-bar colour.
    func menuBarStatusColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color {
        resolved(status) ?? base.menuBarStatusColor(for: status, darkMenuBar: darkMenuBar)
    }

    func menuBarBlockColor(for status: QuotaStatus, darkMenuBar: Bool) -> Color {
        resolved(status) ?? base.menuBarBlockColor(for: status, darkMenuBar: darkMenuBar)
    }

    private func resolved(_ status: QuotaStatus) -> Color? {
        policy.color(for: status, appearance: palette).map { Color($0) }
    }

    // MARK: Accents

    var accentPrimary: Color { base.accentPrimary }
    var accentSecondary: Color { base.accentSecondary }
    var accentGradient: LinearGradient { base.accentGradient }
    var pillGradient: LinearGradient { base.pillGradient }
    var shareGradient: LinearGradient { base.shareGradient }

    // MARK: Interactive States

    var hoverOverlay: Color { base.hoverOverlay }
    var pressedOverlay: Color { base.pressedOverlay }

    // MARK: Progress Bar

    var progressTrack: Color { base.progressTrack }
}
