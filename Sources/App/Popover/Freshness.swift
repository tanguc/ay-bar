import Domain
import Foundation
import Providers

/// The footer's line: when the numbers on screen were read, and from where.
enum Freshness {
    @MainActor
    static func line(_ accounts: [Account]) -> String {
        let read = accounts.filter { $0.snapshot != nil }
        guard let last = read.compactMap(\.snapshot?.capturedAt).max() else { return "Not updated yet" }
        if read.allSatisfy({ $0.lastError != nil }) { return "Last updated \(QuotaTime.briefly(last))" }
        let sources = Set(read.map { $0.readsThroughGateway ? "ay-gateway" : $0.answeredByLabel ?? "" })
        guard sources.count == 1, let source = sources.first, !source.isEmpty else { return "Updated \(QuotaTime.briefly(last))" }
        return "Updated \(QuotaTime.briefly(last)) via \(source)"
    }
}

extension QuotaTime {
    /// The time alone today, the day with it before that
    static func briefly(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        calendar.isDate(date, inSameDayAs: now) ? clock(date, calendar: calendar)
            : moment(date, now: now, calendar: calendar)
    }
}
