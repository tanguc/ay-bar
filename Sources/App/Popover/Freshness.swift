// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Domain
import Foundation
import Providers
import SwiftUI

/// The footer's line: when the numbers on screen were read, and from where.
enum Freshness {
    /// When alone, for a narrow place
    static func short(_ line: String) -> String {
        let end = [", next read", " via "].compactMap { line.range(of: $0)?.lowerBound }.min()
        return String(line[..<(end ?? line.endIndex)])
    }

    @MainActor
    static func line(_ accounts: [Account], nextRead: Date? = nil) -> String {
        let read = accounts.filter { $0.snapshot != nil }
        guard let last = read.compactMap(\.snapshot?.capturedAt).max() else { return "Not updated yet" }
        if let nextRead { return "Updated \(QuotaTime.briefly(last)), next read at \(QuotaTime.briefly(nextRead))" }
        let waits = read.compactMap { account -> Date? in
            guard case .rateLimited(let retryAt)? = account.lastError as? UsageError else { return nil }
            return retryAt
        }
        if waits.count == read.count, let next = waits.min(), next > Date() {
            return "Updated \(QuotaTime.briefly(last)), next read at \(QuotaTime.briefly(next))"
        }
        if read.allSatisfy({ $0.lastError != nil || $0.showsKeptNumbers }) { return "Last updated \(QuotaTime.briefly(last))" }
        let sources = Set(read.map { $0.readsThroughGateway ? "ay-gateway" : $0.answeredByLabel ?? "" })
        guard sources.count == 1, let source = sources.first, !source.isEmpty else { return "Updated \(QuotaTime.briefly(last))" }
        return "Updated \(QuotaTime.briefly(last)) via \(source)"
    }

    /// How old numbers get while all is well: two refreshes should have brought
    /// newer ones by then. `nil` while background refresh is off.
    static func oldAfter(_ interval: RefreshInterval, wait: Duration?) -> TimeInterval? {
        interval.seconds.map { 2 * max(TimeInterval($0), (wait ?? .zero) / .seconds(1)) }
    }

    /// Since when an account has no newer numbers, once that is too long
    @MainActor
    static func oldSince(_ account: Account, after limit: TimeInterval?, now: Date = Date()) -> Date? {
        guard let limit, account.isCounted, let read = account.snapshot?.capturedAt, now.timeIntervalSince(read) > limit else { return nil }
        return read
    }

    /// The footer's line when numbers on screen are too old: what is said in
    /// full, and in a narrow place
    @MainActor
    static func warning(_ accounts: [Account], after limit: TimeInterval?, now: Date = Date()) -> (full: String, short: String)? {
        let read = accounts.filter { $0.isCounted && $0.snapshot != nil }
        let old = read.compactMap { oldSince($0, after: limit, now: now) }
        guard let oldest = old.min(), let newest = read.compactMap(\.snapshot?.capturedAt).max() else { return nil }
        if old.count == read.count {
            let since = "Not updated since \(QuotaTime.briefly(newest, now: now))"
            return (since, since)
        }
        let from = "oldest from \(QuotaTime.briefly(oldest, now: now))"
        return ("Updated \(QuotaTime.briefly(newest, now: now)), \(from)", from.prefix(1).uppercased() + from.dropFirst())
    }

    /// The first moment a refresh of `accounts` brings anything new; `nil`
    /// when at least one of them can be read now. An account that waits for
    /// the person, paused or never signed in, has nothing to read.
    @MainActor
    static func nextRead(_ accounts: [Account], of next: (Account) -> Date?) -> Date? {
        let times = accounts.filter { !AccountState.of($0).isIdle }.map(next)
        guard !times.isEmpty, !times.contains(where: { $0 == nil }) else { return nil }
        return times.compactMap(\.self).min()
    }
}

extension QuotaTime {
    /// The time alone today, the day with it before that
    static func briefly(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now) ? clock(date, calendar: calendar)
            : moment(date, now: now, calendar: calendar)
    }
}

/// The footer's line. It looks at the clock itself: when refreshes stop,
/// nothing else would redraw it.
struct NumbersAge: View {
    let accounts: [Account]
    /// What it says while the numbers are new enough
    let line: String
    let limit: TimeInterval?
    @Environment(\.appTheme) private var theme

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let old = Freshness.warning(accounts, after: limit)
            HStack(spacing: 5) {
                if old != nil {
                    Image(systemName: "exclamationmark.triangle.fill").ayFont(10).accessibilityHidden(true)
                }
                ViewThatFits(in: .horizontal) {
                    Text(old?.full ?? line).lineLimit(1)
                    Text(old?.short ?? Freshness.short(line)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .ayFont(11, old == nil ? .regular : .semibold)
            .foregroundStyle(old == nil ? theme.textTertiary : theme.statusWords(for: .warning))
            .help(old.map { "\($0.full). Two refreshes should have brought newer numbers by now." } ?? line)
            .accessibilityElement(children: .combine)
        }
    }
}
