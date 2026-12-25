// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import GatewayUsage
import Quotas

/// What several logins used together. The gateway adds up its own accounts,
/// in one answer; a tool's own logs are another place, and their days are
/// added to it. `places` says which are in the total.
@MainActor
public struct UsageTotal {
    /// Where numbers come from
    public enum Place: Sendable, Hashable {
        case gateway, logs
    }

    /// Every login the gateway counts, as one
    public let gateway: AccountsUsage?
    /// The logins read from their tool's own logs
    public let logs: [UsageHistory]

    public init(_ histories: [UsageHistory]) {
        let counted = histories.compactMap(\.gateway)
        gateway = counted.first?.with(Array(counted.dropFirst()))
        logs = histories.filter { $0.gateway == nil }
    }

    /// Today against yesterday, `nil` when neither holds anything.
    public var report: DailyUsageReport? {
        DailyUsageReport.summed(([gateway?.report] + logs.map(\.report)).compactMap(\.self))
            .flatMap { $0.today.isEmpty && $0.previous.isEmpty ? nil : $0 }
    }

    public var week: Days { merged(gateway?.week, logs.compactMap(\.lastSevenDays)) }
    public var month: Days { merged(gateway?.month, logs.compactMap(\.lastThirtyDays)) }
    public var year: Days { merged(gateway?.year, logs.compactMap(\.lastYear)) }

    /// The places that used anything in the last thirty days.
    public var places: Set<Place> {
        var places: Set<Place> = []
        if gateway?.month?.isEmpty == false { places.insert(.gateway) }
        if logs.contains(where: { $0.lastThirtyDays != nil }) { places.insert(.logs) }
        return places
    }

    public var calendar: Calendar { gateway?.calendar ?? logs.first?.calendar ?? .current }

    /// The gateway's part again; the logs are read with their logins.
    public func read() async { await gateway?.read() }

    public func readYear() async {
        await withTaskGroup(of: Void.self) { group in
            if let gateway { group.addTask { await gateway.readYear() } }
            for log in logs { group.addTask { await log.readYear() } }
        }
    }

    /// Any run of days. Throws a `UsageProblem` when the gateway's part is
    /// missing, so a total never leaves it out in silence.
    public func days(in range: DateRange) async throws -> Days {
        var read: [Days] = []
        if let gateway { read.append(try await gateway.days(in: range)) }
        for log in logs { read.append(try await log.days(in: range)) }
        return merged(nil, read)
    }

    public func hours(of day: Date) async throws -> [UsageSpan] {
        try await spans(UsageSpan.hours(of: day, calendar: calendar)) { try await $0.hours(of: day) }
    }

    public func minutes(of hour: Date) async throws -> [UsageSpan] {
        try await spans(UsageSpan.minutes(of: hour)) { try await $0.minutes(of: hour) }
    }

    private func spans(_ intervals: [DateInterval], _ ask: (AccountsUsage) async throws -> [UsageSpan]) async throws -> [UsageSpan] {
        var read: [[UsageSpan]] = []
        if let gateway { read.append(try await ask(gateway)) }
        for log in logs { read.append(await log.spans(in: intervals)) }
        return read.count == 1 ? read[0] : UsageSpan.merged(read)
    }

    /// One place's answer stays as it is.
    private func merged(_ counted: Days?, _ read: [Days]) -> Days {
        let all = [counted].compactMap(\.self) + read
        return all.count == 1 ? all[0] : Days.merged(all)
    }
}
