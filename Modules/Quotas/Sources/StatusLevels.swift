// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation

/// WHERE LOW STARTS: the two percentages left under which a quota reads
/// warning and critical (Settings → Notify). The one place that compares a
/// percentage with a level; bars, menu bar, cards, themes and notifications
/// read the status it gives.
public struct StatusLevels: Sendable, Equatable, Hashable {
    public static let defaultWarning = 25
    public static let defaultCritical = 10
    public static let standard = StatusLevels()

    /// Warning under this percentage left, 2 to 99
    public let warning: Int
    /// Critical under this percentage left, always below `warning`
    public let critical: Int

    /// Out-of-range values are brought back in range, so a hand-edited
    /// settings file can never put critical above warning.
    public init(warning: Int = defaultWarning, critical: Int = defaultCritical) {
        self.warning = min(99, max(2, warning))
        self.critical = min(self.warning - 1, max(1, critical))
    }

    public func status(percentLeft: Double) -> QuotaStatus {
        if percentLeft <= 0 { return .depleted }
        if percentLeft < Double(critical) { return .critical }
        if percentLeft < Double(warning) { return .warning }
        return .healthy
    }
}
