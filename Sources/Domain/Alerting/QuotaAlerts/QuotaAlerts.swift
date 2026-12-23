import Foundation
import Observation

/// *Quota alerts* (#68): the person's own percentages — *tell me below 35%* —
/// beside the status alerts at the warning level, the critical level and empty. After each refresh it says once
/// that a login fell below one, and again only after the login climbed back a
/// point above it. It follows refreshes through `QuotaMonitor.onRefreshed`, so
/// the Monitor knows nothing of it ([design](docs/features/alerting/quota-alerts/design.md)).
@MainActor
@Observable
public final class QuotaAlerts {
    /// How many percentages the person can keep.
    nonisolated public static let most = 5
    /// Percentages the status alerts already say, so the person's list doesn't
    /// repeat them. When status follows the forecast, only empty is a fixed one.
    public var alreadyAlerted: Set<Int> {
        let policy = readPolicy()
        return policy.followsForecast ? [0] : [policy.levels.warning, policy.levels.critical, 0]
    }

    /// Why a percentage wasn't added, in words Settings can print.
    public enum Refusal: Error, Equatable, LocalizedError {
        case notAPercent
        case alreadyAlerted(Int)
        case alreadyListed(Int)
        case full

        public var errorDescription: String? {
            switch self {
            case .notAPercent: "Enter a whole percent from 1 to 99."
            case .alreadyAlerted(let percent): "Already alerted: ay-bar tells you at \(percent)%."
            case .alreadyListed(let percent): "\(percent)% is already on the list."
            case .full: "Up to \(QuotaAlerts.most) percentages."
            }
        }
    }

    /// The person's percentages, highest first.
    public private(set) var percents: [Int]

    @ObservationIgnored private let settings: any QuotaAlertSettingsRepository
    @ObservationIgnored private let destination: any AlertDestination
    @ObservationIgnored private let readPolicy: @MainActor () -> StatusPolicy
    /// Per login, the percentages it was told it fell below and hasn't
    /// climbed back from. Kept in memory, so the first usage read after a
    /// launch is where changes start from.
    @ObservationIgnored private var told: [String: Set<Int>] = [:]

    public init(settings: any QuotaAlertSettingsRepository, destination: any AlertDestination,
                policy: @escaping @MainActor () -> StatusPolicy = { .absolute }) {
        self.readPolicy = policy
        self.settings = settings
        self.destination = destination
        self.percents = settings.quotaAlertPercents().sorted(by: >)
    }

    /// Adds what the person typed — `35` or `35%`.
    public func add(_ entry: String) throws(Refusal) {
        let digits = entry.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
        guard let percent = Int(digits), (0...99).contains(percent) else { throw .notAPercent }
        if alreadyAlerted.contains(percent) { throw .alreadyAlerted(percent) }
        guard percent >= 1 else { throw .notAPercent }
        if percents.contains(percent) { throw .alreadyListed(percent) }
        guard percents.count < Self.most else { throw .full }
        keep(percents + [percent])
    }

    public func remove(_ percent: Int) {
        keep(percents.filter { $0 != percent })
    }

    /// After a refresh: tells the lowest percentage `login` just fell below,
    /// one alert however many it passed at once. `usage` is what the person
    /// sees — hidden quotas already left out.
    /// - Parameters:
    ///   - isStart: the first usage read since the launch, which is noted and
    ///     not told
    ///   - isBesideStatus: a status alert was told on the same refresh
    public func review(_ login: String, named name: String, provider: String, usage: UsageSnapshot?,
                       isStart: Bool = false, isBesideStatus: Bool = false) async {
        guard let left = usage.flatMap(Self.lowestShare) else { return }
        var below = told[login] ?? []
        var lowest: Int?
        for percent in percents where !alreadyAlerted.contains(percent) {
            if left < Double(percent) {
                if below.insert(percent).inserted { lowest = min(lowest ?? percent, percent) }
            } else if left >= Double(percent + 1) {
                below.remove(percent)
            }
        }
        told[login] = below
        guard let lowest, !isStart else { return }
        await destination.announce(.quota(QuotaAlert(login: name, providerId: provider, below: lowest,
                                                     left: Int(left.rounded(.down)), isBesideStatus: isBesideStatus)))
    }

    /// Follows every refresh of `monitor`: the login and its usage as the
    /// person sees it.
    /// - Parameters:
    ///   - status: the status alerts, which must follow `monitor` already
    ///   - name: what a login is called; as the lineup names it unless given
    public func follow(_ monitor: QuotaMonitor, beside status: StatusAlerts? = nil, name: (@MainActor (Account) -> String)? = nil) {
        var started: Set<String> = []
        monitor.onRefreshed { [weak monitor] login in
            guard let monitor, let usage = monitor.usage(of: login) else { return }
            let isStart = started.insert(login.id).inserted
            await self.review(login.id, named: name?(login) ?? monitor.lineupName(of: login), provider: login.providerId,
                              usage: usage, isStart: isStart, isBesideStatus: status?.justTold.contains(login.id) == true)
        }
    }

    private func keep(_ list: [Int]) {
        percents = list.sorted(by: >)
        settings.setQuotaAlertPercents(percents)
    }

    /// The lowest share left among the quotas: a share as it is, money with a
    /// ceiling as its part of it; a balance without one has no share.
    private static func lowestShare(_ usage: UsageSnapshot) -> Double? {
        usage.quotas.compactMap { quota -> Double? in
            switch quota.left {
            case .share(let percent): percent
            case .money(let money, of: let ceiling?) where ceiling.amount > 0:
                NSDecimalNumber(decimal: money.amount / ceiling.amount * 100).doubleValue
            case .money: nil
            }
        }.min()
    }
}
