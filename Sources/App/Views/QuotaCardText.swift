import Foundation
import Domain

/// The words on a quota card.
enum QuotaCardText {
    /// The label over a budget card's amount: extra usage is billed by the
    /// month, an API cost is just what was spent.
    static func spentLabel(for kind: CostUsage.Kind) -> String {
        switch kind {
        case .extraUsage: "SPENT THIS MONTH"
        case .apiCost: "SPENT"
        }
    }

    /// The forecast line under a quota's *Resets in…*: *Runs out in 38m —
    /// 34m before it resets*, or *Lasts until it resets*. `nil` — no line —
    /// when the quota has no forecast (CANONICAL_MODEL §5).
    static func forecastLine(for quota: UsageQuota, at now: Date = Date()) -> String? {
        switch quota.forecast(at: now) {
        case nil: nil
        case .lastsUntilReset: "Lasts until it resets"
        case .runsOut(let runsOutIn, let beforeReset):
            "Runs out in \(duration(runsOutIn)) — \(duration(beforeReset)) before it resets"
        }
    }

    /// The tooltip every forecast line carries: it is the window's average,
    /// not a promise about the next burst.
    static let forecastQualifier = "at this pace"

    /// fork: the forecast as one verdict, its time on the same clock as the
    /// reset line: "Lasts until reset", "Runs out ~Wed 02:00, 1d 15h early".
    struct Verdict: Equatable {
        let text: String
        let runsOut: Bool
    }

    static func verdict(for quota: UsageQuota, at now: Date = Date(), calendar: Calendar = .current,
                        locale: Locale = .current) -> Verdict? {
        switch quota.forecast(at: now) {
        case nil: return nil
        case .lastsUntilReset: return Verdict(text: "Lasts until reset", runsOut: false)
        case .runsOut(let runsOutIn, let beforeReset):
            let empty = now.addingTimeInterval(runsOutIn / .seconds(1))
            return Verdict(text: "Runs out ~\(resetDay(empty, now: now, calendar: calendar, locale: locale)), \(duration(beforeReset)) early",
                           runsOut: true)
        }
    }

    /// fork: when a reset lands, on the clock: "18:00" today, "tomorrow 09:00",
    /// "Thu 18:00" within the week, "3 Jan 18:00" further out.
    static func resetDay(_ date: Date, now: Date = Date(), calendar: Calendar = .current,
                         locale: Locale = .current) -> String {
        func format(_ template: String) -> String {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate(template)
            return formatter.string(from: date)
        }
        let clock = format("jmm")
        if calendar.isDate(date, inSameDayAs: now) { return clock }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow \(clock)"
        }
        let startOfToday = calendar.startOfDay(for: now)
        if let days = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: date)).day,
           days < 7 {
            return "\(format("EEE")) \(clock)"
        }
        return "\(format("dMMM")) \(clock)"
    }

    /// A compact duration: *42s*, *38m*, *3h*, *1h 12m*, *2d 5h*.
    static func duration(_ duration: Duration) -> String {
        let total = max(0, Int((duration / .seconds(1)).rounded()))
        if total < 60 { return "\(total)s" }

        let minutes = total / 60
        if minutes < 60 { return "\(minutes)m" }

        let hours = minutes / 60
        if hours < 24 {
            let remainder = minutes % 60
            return remainder == 0 ? "\(hours)h" : "\(hours)h \(remainder)m"
        }

        let days = hours / 24
        let remainder = hours % 24
        return remainder == 0 ? "\(days)d" : "\(days)d \(remainder)h"
    }

    /// A budget's status as a phrase under its amount ("On track"), not a badge.
    static func budgetPhrase(_ status: BudgetStatus) -> String {
        let words = status.badgeText.lowercased()
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

/// The words a quota line prints — the ring card's rows under the ring and
/// the *Bars* page's lines, which used to keep a copy each.
enum QuotaLineText {
    /// When the quota resets, for a narrow column: "2h 05m", "2d 1h", "soon".
    /// The column's place under the quota's name says that it is the reset.
    static func shortReset(_ quota: UsageQuota) -> String? {
        if let left = quota.timeUntilReset { return countdown(left) }
        guard var text = quota.resetText else { return nil }
        for word in ["resets ", "in "] where text.lowercased().hasPrefix(word) { text = String(text.dropFirst(word.count)) }
        return text
    }

    /// The whole sentence behind it, for the help and VoiceOver
    static func fullReset(_ quota: UsageQuota) -> String? { quota.resetDescriptionWithClock ?? quota.resetText }

    private static func countdown(_ left: TimeInterval) -> String {
        let minutes = Int(max(0, left) / 60)
        let hours = minutes / 60
        if hours >= 24 { return "\(hours / 24)d \(hours % 24)h" }
        if hours > 0 { return "\(hours)h \(String(format: "%02d", minutes % 60))m" }
        return minutes > 0 ? "\(minutes)m" : "soon"
    }

    /// The quota's word: its compact title, or its type's name — with the
    /// login's name first when several logins need telling apart.
    static func title(_ quota: UsageQuota, login: String? = nil, shown: (String) -> String = { $0 }) -> String {
        let name = QuotaLabel(quota).name
        return login.map { "\(shown($0)) · \(name)" } ?? name
    }

    /// A percentage in the person's display mode; a balance as its amount.
    static func value(_ quota: UsageQuota, mode: UsageDisplayMode) -> String {
        if quota.isBalance, let dollars = quota.formattedDollarRemaining { return dollars }
        return "\(Int(quota.displayPercent(mode: mode)))%"
    }
}
