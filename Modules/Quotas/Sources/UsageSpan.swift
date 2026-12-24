// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation

/// What a stretch of time shorter than a day spent, split by model: an hour
/// of a day, a minute of an hour, the last five minutes. Read from the log
/// when asked for and never kept, unlike a day.
public struct UsageSpan: Sendable, Equatable, Identifiable {
    public let interval: DateInterval
    /// One line per model, in name order, the unnamed line last.
    public let lines: [ModelUsageLine]

    public var id: Date { interval.start }

    public init(interval: DateInterval, lines: [ModelUsageLine]) {
        self.interval = interval
        self.lines = lines
    }

    public var spend: Spend { lines.reduce(.none) { $0 + $1.spend } }
    public var isEmpty: Bool { lines.isEmpty }

    /// The hours of `day`, each on the clock: 23 or 25 of them when the
    /// clocks change.
    public static func hours(of day: Date, calendar: Calendar) -> [DateInterval] {
        guard let whole = calendar.dateInterval(of: .day, for: day) else { return [] }
        return steps(of: 3600, in: whole)
    }

    /// The minutes of the hour that starts at `hour`.
    public static func minutes(of hour: Date) -> [DateInterval] {
        steps(of: 60, in: DateInterval(start: hour, duration: 3600))
    }

    private static func steps(of length: TimeInterval, in whole: DateInterval) -> [DateInterval] {
        stride(from: whole.start.timeIntervalSinceReferenceDate, to: whole.end.timeIntervalSinceReferenceDate, by: length)
            .map { DateInterval(start: Date(timeIntervalSinceReferenceDate: $0), duration: length) }
    }

    /// The same stretches read from several logs, as one: each model's lines added up.
    public static func merged(_ reads: [[UsageSpan]]) -> [UsageSpan] {
        var lines: [DateInterval: [ModelUsageLine]] = [:]
        for span in reads.joined() { lines[span.interval, default: []] += span.lines }
        return lines.map { UsageSpan(interval: $0.key, lines: ModelUsageLine.summed($0.value)) }
            .sorted { $0.interval.start < $1.interval.start }
    }
}
