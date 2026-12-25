import Foundation
import Observation

/// One provider's logins, as the recap asks them: the days they last read
/// (`UsageTotal.month`, which changes when their usage does), and their
/// days in a range, already one (`UsageTotal.days(in:)`).
public struct RecapPart: Sendable {
    public let providerId: String
    public let lastRead: @MainActor () -> Days?
    public let days: @MainActor (DateRange) async throws -> Days

    public init(providerId: String,
                lastRead: @escaping @MainActor () -> Days?,
                days: @escaping @MainActor (DateRange) async throws -> Days) {
        self.providerId = providerId
        self.lastRead = lastRead
        self.days = days
    }
}

/// *RECAP*'s ranges across the lineup: for each `RecapRange`, every login's
/// days in the range and the range before, by provider — two logins of one
/// provider as one (`Days.merged`) — read into a `Recap` that carries its
/// range. It decides for itself when it is stale: another range than the ones
/// it was read for, or a login whose days were read again. It cuts no days and
/// picks no unit — those are `UsageHistory.days(in:)`'s and `Recap`'s.
@MainActor
@Observable
public final class Recaps {
    /// Each range's recap, once read.
    public private(set) var recaps: [RecapRange: Recap] = [:]

    /// What the recaps were read for: the ranges, and each login's last read.
    private struct Reading: Equatable {
        let ranges: [DateRange]
        let providers: [String]
        let usage: [Days?]
    }

    /// What `recaps` were read from, and the read under way, if any.
    @ObservationIgnored private var shown: Reading?
    /// The providers each recap was read for, the missing ones among them
    @ObservationIgnored private var readFor: [RecapRange: Set<String>] = [:]
    @ObservationIgnored private var underWay: Reading?
    @ObservationIgnored private let logins: @MainActor () -> [RecapPart]
    /// The days of every provider but the ones named, as one. `nil` where
    /// the parts can only be added.
    @ObservationIgnored private let whole: @MainActor (Set<String>) -> (@MainActor (DateRange) async throws -> Days)?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    /// - Parameters:
    ///   - logins: the lineup's providers that read usage history, asked at each read.
    ///   - whole: reads all of them but the ones named as one, when something can say that better than their sum.
    ///   - now: the clock.
    ///   - calendar: the person's calendar (`DataSources.calendar()`).
    public init(logins: @escaping @MainActor () -> [RecapPart],
                whole: @escaping @MainActor (Set<String>) -> (@MainActor (DateRange) async throws -> Days)? = { _ in nil },
                now: @escaping () -> Date = Date.init,
                calendar: Calendar) {
        self.logins = logins
        self.whole = whole
        self.now = now
        self.calendar = calendar
    }

    /// The recap over the monitor's lineup: each provider that reads usage
    /// history, its logins added up by the gateway that counts them.
    public convenience init(monitor: QuotaMonitor, now: @escaping () -> Date = Date.init, calendar: Calendar) {
        self.init(logins: { [weak monitor] in
            var histories: [String: [UsageHistory]] = [:]
            var order: [String] = []
            for login in monitor?.lineup ?? [] {
                guard let history = login.usageHistory else { continue }
                if histories[login.providerId] == nil { order.append(login.providerId) }
                histories[login.providerId, default: []].append(history)
            }
            return order.map { id in
                let total = UsageTotal(histories[id] ?? [])
                return RecapPart(providerId: id,
                                 lastRead: { total.month },
                                 days: { try await total.days(in: $0) })
            }
        }, whole: { [weak monitor] missing in
            let total = UsageTotal((monitor?.lineup ?? []).filter { !missing.contains($0.providerId) }.compactMap(\.usageHistory))
            return { try await total.days(in: $0) }
        }, now: now, calendar: calendar)
    }

    /// The recap of `range`, once read.
    public func recap(for range: RecapRange) -> Recap? { recaps[range] }

    /// The recap of `week`, once a read taken after it closed holds it: last
    /// week's recap, when it sums `week`. Nil before a read finished, for the
    /// week the read was taken in (still under way, so not the whole week),
    /// while the read left standing covers other weeks or other providers, and
    /// while a provider is missing: this one is sent out and never corrected.
    public func recap(of week: DateRange) -> Recap? {
        guard readFor[.last(.week)] == Set(logins().map(\.providerId)) else { return nil }
        return recaps[.last(.week)].flatMap { $0.range == week && $0.missing.isEmpty ? $0 : nil }
    }

    /// Reads every range again when one turned or a login's days were read
    /// again since the last read; otherwise reads nothing. A provider that
    /// gives no answer is left out and named, and everything is read again
    /// next time. Such a recap never takes the place of one that has more,
    /// unless a provider was added or removed since.
    public func readIfStale() async {
        let logins = logins()
        let date = now()
        let current = Reading(ranges: RecapRange.allCases.map { $0.range(containing: date, calendar: calendar) },
                              providers: logins.map(\.providerId),
                              usage: logins.map { $0.lastRead() })
        guard current != shown, current != underWay else { return }
        underWay = current

        // Last week is this week's before, and last month this month's: each
        // distinct range is asked once.
        let ranges = RecapRange.allCases.map { range in
            (range, this: range.range(containing: date, calendar: calendar), before: range.rangeBefore(containing: date, calendar: calendar))
        }
        var asked: [DateRange: [String: Days]] = [:]
        var missing: Set<String> = []
        for dates in ranges.flatMap({ [$0.this, $0.before] }) where asked[dates] == nil {
            // one that gave no answer isn't waited for again
            asked[dates] = await days(of: logins.filter { !missing.contains($0.providerId) }, in: dates, missing: &missing)
        }
        var wholes: [DateRange: Days] = [:]
        do {
            if let whole = whole(missing) {
                for dates in asked.keys { wholes[dates] = try await whole(dates) }
            }
        } catch {
            if underWay == current { underWay = nil }
            return
        }
        // a provider of which one place gave no answer stays in, and the
        // recap names the place
        let places = Set((asked.values.flatMap(\.values) + wholes.values).flatMap(\.missing))
        let left = missing.union(places)
        // A newer read started meanwhile: its recaps are the ones to keep.
        guard underWay == current else { return }
        underWay = nil
        // A cancelled read may have stopped short: it is read again next time.
        guard !Task.isCancelled else { return }
        let providers = Set(current.providers)
        for (range, this, before) in ranges {
            if let old = recaps[range], old.range == this, readFor[range] == providers, left.isStrictSuperset(of: old.missing) { continue }
            let parts = { (dates: DateRange) in (asked[dates] ?? [:]).filter { !missing.contains($0.key) } }
            recaps[range] = Recap(range: this, this: parts(this), before: parts(before), whole: wholes[this], wholeBefore: wholes[before],
                                  missing: left.sorted())
            readFor[range] = providers
        }
        if left.isEmpty { shown = current }
    }

    /// Each provider's days in `range`; two logins of one provider read as
    /// one. They are asked at once, so a gateway that is down is waited for once.
    private func days(of logins: [RecapPart], in range: DateRange, missing: inout Set<String>) async -> [String: Days] {
        let answers = await withTaskGroup(of: (Int, Days?).self) { group in
            for (index, login) in logins.enumerated() {
                group.addTask { (index, try? await login.days(range)) }
            }
            var answers: [Int: Days?] = [:]
            for await (index, days) in group { answers[index] = days }
            return answers
        }
        var read: [String: [Days]] = [:]
        for (index, login) in logins.enumerated() {
            if let days = answers[index] ?? nil { read[login.providerId, default: []].append(days) } else { missing.insert(login.providerId) }
        }
        return read.mapValues(Days.merged)
    }
}
