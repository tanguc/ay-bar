import DataSources
import Foundation
import GatewayUsage
import Observation
import Quotas

/// *TODAY'S USAGE* — what one login used, day by day: what ay-gateway
/// counted for it, or its tool's own logs on this Mac. Not a meter: nothing is left or judged, and the
/// monitor never refreshes it; it is read when the popover opens. The login
/// owns it, as `account.usageHistory` (CANONICAL §2.1); how the days are
/// extracted is its provider's `usageHistory`, run as a `UsageLog`.
@MainActor
@Observable
public final class UsageHistory {
    /// Today's and yesterday's usage, once read and when either holds any.
    public var report: DailyUsageReport? {
        guard let gateway else { return ownReport }
        return gateway.report.flatMap { $0.today.isEmpty && $0.previous.isEmpty ? nil : $0 }
    }
    /// *DAILY USAGE — LAST 30 DAYS*: the thirty days ending today, oldest
    /// first, once read and when any of them holds usage.
    public var lastThirtyDays: Quotas.Days? { gateway == nil ? ownMonth : Self.used(gateway?.month) }
    /// *USAGE INSIGHTS*: the last year ending today, oldest first, once read
    /// and when any of them holds usage — the heatmap's range and the mix's.
    /// `nil` until `readYear()`, which only a shown year section asks for.
    public var lastYear: Quotas.Days? { gateway == nil ? ownYear : Self.used(gateway?.year) }

    /// The seven days ending today.
    public var lastSevenDays: Quotas.Days? {
        gateway == nil ? ownMonth.map { Quotas.Days(Array($0.stats.suffix(7)), knowsCost: $0.hasCost) } : Self.used(gateway?.week)
    }

    /// The gateway's numbers, when the gateway counts this login. It adds up
    /// several logins itself: see `UsageTotal`.
    public let gateway: AccountsUsage?
    private var ownReport: DailyUsageReport?
    private var ownMonth: Quotas.Days?
    private var ownYear: Quotas.Days?

    /// Whether a day's cost means anything; without it only tokens do.
    public var knowsCost: Bool { gateway?.knowsCost ?? log.knowsCost }

    /// Whether cost is worth a card: the last thirty days hold one
    /// (`Days.hasCost`), so an idle day or two keeps a priced login's Cost
    /// card, and a log that prices everything at zero never shows `$0.00`.
    public var hasCost: Bool { lastThirtyDays?.hasCost ?? false }

    /// The app this history counts, when it isn't the login's own tool —
    /// another app on this Mac that uses the same plan.
    public let label: String?
    /// Other apps on this Mac that use the same plan, each its own history:
    /// shown under its own name, never added to this one's days.
    public let otherApps: [UsageHistory]
    /// The other apps used today or yesterday — the ones with a card.
    public var usedOtherApps: [UsageHistory] { otherApps.filter { $0.report != nil } }
    /// Whether there was anything to show at the last read — this login's days or another app's.
    public private(set) var hasUsage = false

    private let log: UsageLog
    private let ledger: DayLedger?

    /// - Parameter ledger: where closed days are kept; without one every
    ///   read goes to the logs.
    public init(log: UsageLog, ledger: DayLedger? = nil, label: String? = nil, otherApps: [UsageHistory] = [],
                gateway: AccountsUsage? = nil) {
        self.gateway = gateway
        self.log = log
        self.ledger = ledger
        self.label = label
        self.otherApps = otherApps
    }

    /// A login's history as its definition says, with one history per other
    /// app — each its own log and, under `ledger("<login>/<label>")`, its own
    /// kept days.
    public convenience init(_ definition: UsageLog.Definition, login: String, gateway: AccountsUsage? = nil,
                            log makeLog: (UsageLog.Definition) -> UsageLog,
                            ledger: (String) -> DayLedger? = { _ in nil }) {
        self.init(log: makeLog(definition), ledger: ledger(login), otherApps: (definition.otherApps ?? []).map { app in
            UsageHistory(log: makeLog(app.definition), ledger: ledger("\(login)/\(app.label)"), label: app.label)
        }, gateway: gateway)
    }

    /// One range of dates, every date present. Closed days come from the
    /// ledger; the logs are read only from the first day the ledger doesn't
    /// hold. Throws a `UsageProblem` when the gateway that counts them gives
    /// no answer, which is not the same as nothing used.
    public func days(in range: DateRange) async throws -> Quotas.Days {
        if let gateway { return try await gateway.days(in: range) }
        return await loggedDays(in: range)
    }

    private func loggedDays(in range: DateRange) async -> Quotas.Days {
        let knowsCost = log.knowsCost
        guard let ledger else {
            return Quotas.Days(await log.days(in: range), knowsCost: knowsCost)
        }
        let calendar = log.calendar
        let now = log.currentTime
        let kept = ledger.days(readAs: log.fingerprint)
        let recount = !ledger.countsRequests(readAs: log.fingerprint)
        let dates = range.days(in: calendar)
        guard let firstMissing = dates.first(where: { day in
            guard DayLedger.isClosed(day, at: now, calendar: calendar),
                  let stat = kept[DayLedger.name(of: day, calendar: calendar)] else { return true }
            return recount && !stat.isEmpty && stat.lines.contains { $0.spend.requests == nil }
        }) else {
            return Quotas.Days(dates.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }, knowsCost: knowsCost)
        }

        let read = await log.days(in: DateRange(first: firstMissing, last: range.last, calendar: calendar)).map { day in
            // read again for an older day or for its calls: a tool may have deleted these logs since
            guard let old = kept[DayLedger.name(of: day.date, calendar: calendar)], old.holdsMore(than: day) else { return day }
            return old
        }
        var closed: [String: DailyUsageStat] = [:]
        for day in read where DayLedger.isClosed(day.date, at: now, calendar: calendar) {
            closed[DayLedger.name(of: day.date, calendar: calendar)] = day
        }
        ledger.keep(closed, readAs: log.fingerprint)

        let before = dates.prefix { $0 < firstMissing }.compactMap { kept[DayLedger.name(of: $0, calendar: calendar)] }
        return Quotas.Days(before + read, knowsCost: knowsCost)
    }

    /// Reads the logs again: today against yesterday first, for the cards,
    /// then the last thirty days, for the chart and whether cost is worth a
    /// card. The year is its own read (`readYear`), so a long history never
    /// holds these back. Closed days come from the ledger; a range with
    /// nothing in it is kept as none.
    public func read() async {
        for app in otherApps { await app.read() }
        defer {
            let used = report != nil || !usedOtherApps.isEmpty
            if used != hasUsage { hasUsage = used }
        }
        if let gateway { return await gateway.read() }
        let days = await loggedDays(in: .last(2, endingOn: log.currentTime, calendar: log.calendar))
        guard days.stats.count == 2 else { return }
        let report = DailyUsageReport(today: days.stats[1], previous: days.stats[0])
        ownReport = report.today.isEmpty && report.previous.isEmpty ? nil : report

        let month = await loggedDays(in: .last(30, endingOn: log.currentTime, calendar: log.calendar))
        ownMonth = Self.used(month)
    }

    private static func used(_ days: Quotas.Days?) -> Quotas.Days? { days?.isEmpty == false ? days : nil }

    /// The local calendar its days and hours are counted in.
    public var calendar: Calendar { log.calendar }

    /// Hours of a day or minutes of an hour in the tool's own logs, read when
    /// someone clicks a bar.
    public func spans(in intervals: [DateInterval]) async -> [UsageSpan] {
        await log.spans(in: intervals)
    }

    /// A reader of the log's last minutes, `nil` when it can't be followed.
    /// What the gateway counts comes from its stream instead.
    public func follower() -> UsageFollower? { gateway == nil ? log.follower() : nil }

    /// Reads the last year, for the insights — asked for only while the
    /// *Last year* or *Model mix* section is shown, since a first read of a
    /// long history goes through every log of the year.
    public func readYear() async {
        if let gateway { return await gateway.readYear() }
        ownYear = Self.used(await loggedDays(in: .last(365, endingOn: log.currentTime, calendar: log.calendar)))
    }
}

private extension DailyUsageStat {
    /// By its tokens, or by its cost for a log that keeps no tokens.
    func holdsMore(than other: DailyUsageStat) -> Bool {
        let mine = spend.tokensWithCache, theirs = other.spend.tokensWithCache
        return mine == theirs ? totalCost > other.totalCost : mine > theirs
    }
}
