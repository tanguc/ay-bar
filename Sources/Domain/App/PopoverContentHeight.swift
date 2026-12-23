import Quotas
import DataSources
import Providers
import Foundation

/// Height policy for the popover's scrollable content region.
///
/// Pure math, kept in Domain so it is unit-testable: the cap must never
/// let content push the footer off-screen. The popover chrome (header,
/// tabs, footer) surrounds the scrollable middle,
/// so the cap is the space that remains once the chrome is on screen.
public enum PopoverContentHeight {
    /// Vertical chrome around the scrollable region (header, tabs, footer),
    /// with room for a theme's score line and floor.
    public static let chrome: CGFloat = 200

    /// Tall enough for three accounts, today and a few sessions at once; more
    /// than that scrolls, so the popover never takes the whole of a big screen.
    public static let ceiling: CGFloat = 760

    /// Usable floor for degenerate displays: below this, a usable scroll
    /// region is preferred over strict on-screen fit.
    public static let usableFloor: CGFloat = 200

    /// The max height for the scrollable content region.
    /// - Parameters:
    ///   - visibleScreenHeight: `NSScreen.visibleFrame.height` of the
    ///     screen hosting the popover.
    ///   - scale: the popover's text size, which its chrome grows with.
    public static func maxHeight(visibleScreenHeight: CGFloat, scale: CGFloat = 1) -> CGFloat {
        let available = max(visibleScreenHeight - chrome * scale, usableFloor)
        return min(ceiling * scale, available)
    }
}
