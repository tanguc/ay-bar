import Foundation
import Observation

/// *The week turned, and its recap hasn't gone out* — the one owner of the
/// recap's moment, beside `QuotaAlerts` and `StatusAlerts` in Alerting. It
/// follows the Monitor's refreshes (never a timer of its own), asks the pure
/// `RecapDue` whether a week's recap is due, reads the recap through
/// `Recaps` — the card's own read, never a second one — marks the week
/// sent, and tells the recap destinations ([design](docs/features/alerting/recap-alerts/design.md)).
@MainActor
@Observable
public final class RecapAlerts {
    /// The providers a due recap waits for, by id: their usage couldn't be read.
    public private(set) var waitingFor: [String] = []

    @ObservationIgnored private let destination: any RecapDestination
    private let recaps: Recaps
    /// Each provider's name, by id, asked at the send — handed the words,
    /// never looking them up, as `StatusAlerts` is handed the login's name.
    private let names: @MainActor () -> [String: String]
    private let memory: any RecapSentRepository
    private let calendar: Calendar
    private let now: () -> Date
    /// One review at a time, as `Recaps` reads one at a time: the read
    /// suspends, and refreshes keep arriving meanwhile.
    @ObservationIgnored private var underWay = false
    /// When a read last gave no recap. The days a gateway doesn't give are
    /// asked for again, but not at every refresh: each try reads the logs too.
    @ObservationIgnored private var failedAt: Date?
    static let retryAfter: TimeInterval = 15 * 60

    /// - Parameters:
    ///   - destination: who hears the recap — the webhooks, today.
    ///   - recaps: the card's read of both weeks, shared with the All page.
    ///   - names: each provider's name by id, as the lineup says it.
    ///   - memory: when the last recap went out.
    ///   - calendar: the person's calendar (`DataSources.calendar()`), the
    ///     one the weeks are read in and written in.
    ///   - now: the clock.
    public init(destination: any RecapDestination,
                recaps: Recaps,
                names: @escaping @MainActor () -> [String: String],
                memory: any RecapSentRepository,
                calendar: Calendar,
                now: @escaping () -> Date = Date.init) {
        self.destination = destination
        self.recaps = recaps
        self.names = names
        self.memory = memory
        self.calendar = calendar
        self.now = now
    }

    /// Follows every refresh of `monitor`, as `StatusAlerts` does. A paused
    /// login is never refreshed, so it never brings a moment; a week whose
    /// every refresh failed waits for one that lands.
    public func follow(_ monitor: QuotaMonitor) {
        monitor.onRefreshed { _ in await self.review() }
    }

    /// The once-per-week moment: the week turned, the closed week hasn't gone
    /// out, and it added up to something. The week is marked sent once its
    /// recap has been read — or at once when nobody wants it — and whether
    /// or not a POST arrives, so the next week is the next recap.
    public func review() async {
        guard !underWay else { return }
        underWay = true
        defer { underWay = false }

        let date = now()
        guard let due = RecapDue.week(containing: date, lastSentAt: memory.lastSent(), calendar: calendar) else { return wait(for: []) }
        guard await destination.wantsRecaps() else {
            wait(for: [])
            return memory.setLastSent(date)
        }
        if let failedAt, abs(date.timeIntervalSince(failedAt)) < Self.retryAfter { return }
        await recaps.readIfStale()
        // A read that didn't finish leaves the previous read standing, which
        // holds no recap of the closed week, and one without a provider is
        // never sent. Wait for a refresh whose read completes.
        guard let recap = recaps.recap(of: due.week) else {
            if !Task.isCancelled {
                failedAt = date
                wait(for: recaps.recap(for: .last(.week)).map { $0.range == due.week ? $0.missing : [] } ?? [])
            }
            return
        }
        failedAt = nil
        wait(for: [])
        memory.setLastSent(date)
        // A week that added up to nothing says nothing: silence, not zeros.
        guard !recap.isEmpty else { return }
        await destination.announce(RecapAlert(recap: recap, calendar: calendar, names: names()))
    }

    private func wait(for providers: [String]) {
        if providers != waitingFor { waitingFor = providers }
    }
}
