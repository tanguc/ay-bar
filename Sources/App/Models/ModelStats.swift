// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Observation
import Domain

/// What the Stats page shows: a range, or the day or hour someone opened in it.
@MainActor
@Observable
final class ModelStats {
    enum Range: CaseIterable, Hashable {
        case today, week, month

        var label: String {
            switch self {
            case .today: "Today"
            case .week: "7 days"
            case .month: "30 days"
            }
        }

        var days: Int {
            switch self {
            case .today: 1
            case .week: 7
            case .month: 30
            }
        }
    }

    enum Level: Hashable {
        case days
        case day(Date)
        case hour(Date, of: Date)
    }

    /// Where hours and minutes come from
    typealias Reader = @MainActor ([DateInterval]) async throws -> [UsageSpan]

    private(set) var range: Range = .month
    private(set) var level: Level = .days
    var unit: Days.Unit = .tokens
    /// The hours or minutes of `level`, `nil` until they are read.
    private(set) var detail: [UsageSpan]?

    /// Why they couldn't be read
    private(set) var problem: UsageProblem?

    @ObservationIgnored private var detailLevel: Level?

    func choose(_ range: Range, today: Date) {
        self.range = range
        go(range == .today ? .day(today) : .days)
    }

    /// A bar was clicked: a day opens its hours, an hour its minutes.
    func open(_ bar: UsageSpan) {
        switch level {
        case .days: go(.day(bar.interval.start))
        case .day(let day): go(.hour(bar.interval.start, of: day))
        case .hour: break
        }
    }

    func back() {
        switch level {
        case .days: break
        case .day: if range != .today { go(.days) }
        case .hour(_, let day): go(.day(day))
        }
    }

    var canGoBack: Bool {
        switch level {
        case .days: false
        case .day: range != .today
        case .hour: true
        }
    }

    private func go(_ next: Level) {
        guard next != level else { return }
        level = next
        detail = nil
        problem = nil
        detailLevel = nil
    }

    /// Why the bars on screen are old. Without bars the problem stands in their place.
    var detailProblem: UsageProblem? { detail == nil ? nil : problem }

    /// Reads the open day or hour. Called again when the day's own numbers
    /// moved; what is on screen stays until the new read is in.
    func read(_ readers: [Reader], calendar: Calendar) async {
        let level = level
        let intervals: [DateInterval]
        switch level {
        case .days: return
        case .day(let day): intervals = UsageSpan.hours(of: day, calendar: calendar)
        case .hour(let hour, _): intervals = UsageSpan.minutes(of: hour)
        }
        var reads: [[UsageSpan]] = []
        var problem: UsageProblem?
        do {
            for reader in readers { reads.append(try await reader(intervals)) }
        } catch {
            guard let known = error as? UsageProblem else { return }
            problem = known
        }
        guard !Task.isCancelled, level == self.level else { return }
        if problem != self.problem { self.problem = problem }
        // what is on screen stays, and says why it is old
        guard problem == nil else { return }
        let spans = Self.named(UsageSpan.merged(reads))
        if spans != detail { detail = spans }
        detailLevel = level
    }

    /// The range's bars: a day each, its models under their short names.
    static func bars(_ days: Days, last count: Int, calendar: Calendar) -> [UsageSpan] {
        named(days.stats.suffix(count).map { day in
            UsageSpan(interval: calendar.dateInterval(of: .day, for: day.date) ?? DateInterval(start: day.date, duration: 86_400),
                      lines: day.lines)
        })
    }

    /// The colours of the range on show, whichever of its days or hours is
    /// open. A model that only the open day names comes after the range's.
    func colors(in month: Days, onShow lines: [ModelUsageLine]) -> ModelColorKey {
        let whole = ModelName.named(month.stats.suffix(range.days).flatMap(\.lines))
        let ranked = [whole, lines].flatMap { ModelTop.ranked($0) { $0.amount(in: unit) } }
        return ModelColorKey(ranked.map(\.model))
    }

    /// One bar's models from the top down, in the table's `order` read upwards.
    static func stacked(_ lines: [ModelUsageLine], in order: [String]) -> [ModelUsageLine] {
        order.reversed().compactMap { model in lines.first { $0.model == model } }
    }

    private static func named(_ spans: [UsageSpan]) -> [UsageSpan] {
        spans.map { UsageSpan(interval: $0.interval, lines: ModelName.named($0.lines)) }
    }
}

extension Spend {
    /// What a bar's height and a row's share stand for. *Tokens* holds cache
    /// too here, as the Tokens card does.
    func amount(in unit: Days.Unit) -> Double {
        unit == .tokens ? Double(tokensWithCache) : value(in: unit)
    }
}
