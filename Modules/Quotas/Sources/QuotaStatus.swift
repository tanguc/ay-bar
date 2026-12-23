import Foundation

/// Represents the health status of a usage quota.
/// Rich domain model - status is determined by business rules, not UI logic.
///
/// - Note: Interim — today's shape, moved unchanged into the kernel.
///   Final version (docs/architecture/CANONICAL_MODEL.md) — becomes `Status`, derived from `Quota.left` under a `StatusPolicy`:
///   depleted at 0 whatever the policy, critical and warning at its levels (§5).
public enum QuotaStatus: Sendable, Equatable, Hashable, Comparable {
    /// Enough left: at or above the warning level
    case healthy
    /// Getting low: under the warning level (25% unless the person changed it)
    case warning
    /// Almost out: under the critical level (10% unless the person changed it)
    case critical
    /// Quota is completely exhausted (0%)
    case depleted

    // MARK: - Factory Methods

    /// The status of a share left. `StatusLevels` is the only place that
    /// compares a percentage with a level.
    public static func from(percentRemaining: Double, levels: StatusLevels = .standard) -> QuotaStatus {
        levels.status(percentLeft: percentRemaining)
    }

    // MARK: - Status Behavior

    /// Whether this status indicates a problem that needs attention
    public var needsAttention: Bool {
        switch self {
        case .healthy:
            false
        case .warning, .critical, .depleted:
            true
        }
    }

    /// The severity level (higher = more severe)
    private var severity: Int {
        switch self {
        case .healthy: 0
        case .warning: 1
        case .critical: 2
        case .depleted: 3
        }
    }

    public static func < (lhs: QuotaStatus, rhs: QuotaStatus) -> Bool {
        lhs.severity < rhs.severity
    }
}
