import Foundation

/// Errors that can occur when probing a CLI
///
/// - Note: Interim — today's shape, moved unchanged into the kernel.
///   Final version (docs/architecture/CANONICAL_MODEL.md) — why there is no usage — the reason a `DataSourceError` carries with the
///   step that failed. Kept as one closed sum; its cases are what `fallbackOn`
///   and `recover` name.
public enum UsageError: Error, Sendable, LocalizedError {
    /// The CLI binary was not found on the system
    case cliNotFound(String)

    /// User needs to log in to the CLI
    case authenticationRequired

    /// OAuth session has expired - user needs to re-authenticate.
    /// The optional hint provides provider-specific recovery instructions.
    case sessionExpired(hint: String? = nil)

    /// The CLI output could not be parsed
    case parseFailed(String)

    /// The fetch timed out waiting for a response
    case timeout

    /// No quota data was available
    case noData

    /// The login is paused, so this fetch did not happen — not a failure to
    /// report, an outcome to say out loud: nothing is recorded, and the login
    /// keeps the numbers it last showed (CANONICAL §5).
    case paused

    /// The login is turned off in ay-gateway: like a pause, nothing is
    /// recorded, and it keeps the numbers it last showed.
    case turnedOff

    /// The CLI needs to be updated
    case updateRequired

    /// User needs to trust the current folder
    case folderTrustRequired

    /// Command execution failed
    case executionFailed(String)

    /// Usage data requires a subscription plan (API billing accounts don't support /usage)
    case subscriptionRequired

    /// The provider's API is rate-limiting us (HTTP 429). `retryAt` is the
    /// earliest time we should try again, derived from the `Retry-After`
    /// header when present or a sensible default otherwise.
    case rateLimited(retryAt: Date)

    /// The plan behind the login ended or a payment is due, so the provider
    /// refuses it. Its last numbers are no longer true. `retryAt` is when it
    /// is tried again, if that is known.
    case planEnded(retryAt: Date? = nil)

    /// The provider refuses the login until its owner confirms the account, on
    /// the page at `url` if one was given. `retryAt` is when it is tried again.
    case needsVerification(url: URL? = nil, retryAt: Date? = nil)

    /// Whether the provider refuses the account itself: nothing else reads it
    /// either, and its last numbers are no longer true.
    public var refusesAccount: Bool {
        switch self {
        case .planEnded, .needsVerification: true
        default: false
        }
    }

    // MARK: - LocalizedError

    public var errorDescription: String? {
        switch self {
        case .cliNotFound(let binary):
            return "CLI not found: \(binary)"
        case .authenticationRequired:
            return "Authentication required. Please log in."
        case .sessionExpired(let hint):
            if let hint {
                return "Session expired. \(hint)"
            }
            return "Session expired. Please log in again."
        case .parseFailed(let reason):
            return "Failed to parse output: \(reason)"
        case .timeout:
            return "Request timed out"
        case .noData:
            return "No usage data available"
        case .paused:
            return "Paused"
        case .turnedOff:
            return "Turned off in the gateway."
        case .updateRequired:
            return "CLI update required"
        case .folderTrustRequired:
            return "Please trust this folder in Claude CLI"
        case .executionFailed(let reason):
            return reason
        case .subscriptionRequired:
            return "Subscription required for usage data"
        case .rateLimited(let retryAt):
            // Relative formatting ("in 30 minutes") is unambiguous across
            // midnight rollovers and more glance-able than an absolute clock
            // time. errorDescription is recomputed on each access, so the
            // string updates naturally as the window ticks down. The format
            // style, unlike RelativeDateTimeFormatter, is in the Foundation
            // Swift ships on Windows.
            let relative = Date.RelativeFormatStyle(presentation: .numeric, unitsStyle: .wide).format(retryAt)
            return "Rate limited. Retrying \(relative)."
        case .planEnded(let retryAt):
            guard let retryAt, retryAt > Date() else { return "Plan ended." }
            let relative = Date.RelativeFormatStyle(presentation: .numeric, unitsStyle: .wide).format(retryAt)
            return "Plan ended. Next try \(relative)."
        case .needsVerification:
            return "This account needs verification."
        }
    }
}

// MARK: - Equatable (hint ignored for sessionExpired)

extension UsageError: Equatable {
    public static func == (lhs: UsageError, rhs: UsageError) -> Bool {
        switch (lhs, rhs) {
        case (.cliNotFound(let a), .cliNotFound(let b)):
            return a == b
        case (.authenticationRequired, .authenticationRequired):
            return true
        case (.sessionExpired, .sessionExpired):
            return true
        case (.parseFailed(let a), .parseFailed(let b)):
            return a == b
        case (.timeout, .timeout):
            return true
        case (.noData, .noData):
            return true
        case (.paused, .paused), (.turnedOff, .turnedOff):
            return true
        case (.updateRequired, .updateRequired):
            return true
        case (.folderTrustRequired, .folderTrustRequired):
            return true
        case (.executionFailed(let a), .executionFailed(let b)):
            return a == b
        case (.subscriptionRequired, .subscriptionRequired):
            return true
        case (.rateLimited(let a), .rateLimited(let b)):
            return a == b
        case (.planEnded(let a), .planEnded(let b)):
            return a == b
        case (.needsVerification(let a, let one), .needsVerification(let b, let other)):
            return a == b && one == other
        default:
            return false
        }
    }
}
