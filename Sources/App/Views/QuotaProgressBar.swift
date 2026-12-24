import SwiftUI
import Domain

// MARK: - Quota Bar

/// A quota's bar with its pace tick under it — the one piece every quota card
/// draws. `WrappedStatCard`, the *Bars* page's line and `QuotaCardView` all
/// used to keep a copy of this shape, and the next change to the tick could
/// drift between them; now there is one.
///
/// The bar reads the display mode the person chose, falling back to *used*
/// when pace is unknown, and its fill follows the status under the person's
/// policy — the same words the quota's headline number prints.
struct QuotaCardBar: View {
    let quota: UsageQuota
    var animate: Bool = true
    var delay: Double = 0

    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared

    /// Effective display mode: falls back to `.used` when pace is unknown.
    private var displayMode: UsageDisplayMode {
        settings.usageDisplayMode == .pace && quota.pace == .unknown ? .used : settings.usageDisplayMode
    }

    var body: some View {
        VStack(spacing: 1) {
            QuotaProgressBar(
                percent: quota.displayProgressPercent(mode: displayMode),
                fill: theme.progressGradient(for: quota.status(under: settings.statusPolicy)),
                animate: animate,
                delay: delay
            )

            // Expected pace tick mark
            if let expectedPercent = quota.expectedProgressPercent(mode: displayMode) {
                GeometryReader { geo in
                    let tickX = geo.size.width * max(0, min(100, expectedPercent)) / 100
                    Path { path in
                        path.move(to: CGPoint(x: tickX - 3, y: 4))
                        path.addLine(to: CGPoint(x: tickX + 3, y: 4))
                        path.addLine(to: CGPoint(x: tickX, y: 0))
                        path.closeSubpath()
                    }
                    .fill(theme.paceMark ?? quota.paceLevel?.displayColor ?? theme.textTertiary)
                    .opacity(animate ? 1 : 0)
                    .animation(.easeIn(duration: 0.3).delay(delay + 0.5), value: animate)
                }
                .frame(height: 5)
            }
        }
        .help(quota.paceTickHelp(mode: displayMode) ?? "")
    }
}

// MARK: - Progress Bar

/// A quota's or a budget's bar: a thin flat track.
struct QuotaProgressBar<Fill: ShapeStyle>: View {
    /// 0–100; clamped.
    let percent: Double
    let fill: Fill
    var animate: Bool = true
    var delay: Double = 0

    @Environment(\.appTheme) private var theme

    private var fraction: Double { max(0, min(100, percent)) / 100 }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(theme.progressTrack)
                RoundedRectangle(cornerRadius: 3)
                    .fill(fill)
                    .frame(width: animate ? geo.size.width * fraction : 0)
                    .animation(.spring(response: 0.8, dampingFraction: 0.7).delay(delay + 0.2), value: animate)
            }
        }
        .frame(height: 5)
    }
}

/// How many of a bar's blocks a percentage lights: to the nearest block,
/// and at least one while anything is left.
enum ProgressBlocks {
    static func filled(percent: Double, of count: Int) -> Int {
        guard percent > 0, count > 0 else { return 0 }
        let nearest = Int((min(100, percent) / 100 * Double(count)).rounded())
        return min(count, max(1, nearest))
    }
}
