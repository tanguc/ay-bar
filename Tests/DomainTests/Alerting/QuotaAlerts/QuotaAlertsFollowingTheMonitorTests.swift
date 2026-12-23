import Foundation
import Mockable
import Testing
@testable import Domain

/// *Quota alerts* follow the Monitor's refreshes: each login's usage as the
/// person sees it, named as the lineup names it, with its provider.
@MainActor
@Suite
struct QuotaAlertsFollowingTheMonitorTests {
    private struct TestClock: Clock {
        func sleep(for duration: Duration) async throws {}
        func sleep(nanoseconds: UInt64) async throws {}
    }

    private final class Kept: QuotaAlertSettingsRepository, @unchecked Sendable {
        func quotaAlertPercents() -> [Int] { [35] }
        func setQuotaAlertPercents(_ percents: [Int]) {}
    }

    /// Refreshes run one after another, so the box is never read from two places at once.
    private final class Lefts: @unchecked Sendable {
        private var lefts: [Double]
        init(_ lefts: [Double]) { self.lefts = lefts }
        func next() -> Double { lefts.count > 1 ? lefts.removeFirst() : lefts[0] }
    }

    private func monitor(_ lefts: [Double]) -> QuotaMonitor {
        let lefts = Lefts(lefts)
        let probe = MockUsageProbe()
        given(probe).isAvailable().willReturn(true)
        given(probe).probe().willProduce { @Sendable in
            UsageSnapshot(providerId: "claude",
                          quotas: [UsageQuota(percentRemaining: lefts.next(), quotaType: .session, providerId: "claude")],
                          capturedAt: Date())
        }
        let product = stubbedProduct("claude", probe: probe, settings: MockRepositoryFactory.makeSettingsRepository())
        return QuotaMonitor(providers: kept([product]), clock: TestClock())
    }

    @Test func `should tell when a refreshed login falls below the person's percent`() async {
        let monitor = monitor([40, 34])
        let told = RecordingDestination()
        QuotaAlerts(settings: Kept(), destination: told).follow(monitor)

        await monitor.refresh(providerId: "claude")
        await monitor.refresh(providerId: "claude")

        #expect(told.quotaAlerts == [QuotaAlert(login: "Claude", providerId: "claude", below: 35, left: 34)])
    }

    @Test func `should take the first refresh after a launch as the starting point`() async {
        let monitor = monitor([20, 19, 60, 30])
        let told = RecordingDestination()
        QuotaAlerts(settings: Kept(), destination: told).follow(monitor)

        for _ in 0..<2 { await monitor.refresh(providerId: "claude") }
        #expect(told.alerts.isEmpty)

        for _ in 0..<2 { await monitor.refresh(providerId: "claude") }
        #expect(told.quotaAlerts.map(\.left) == [30])
    }

    @Test func `should mark an alert that comes with a status alert, and use the name it is given`() async {
        let monitor = monitor([60, 4])
        let told = RecordingDestination()
        let status = StatusAlerts(destination: told)
        status.follow(monitor, name: { _ in "Client" })
        QuotaAlerts(settings: Kept(), destination: told).follow(monitor, beside: status, name: { _ in "Client" })

        for _ in 0..<2 { await monitor.refresh(providerId: "claude") }

        #expect(told.statusAlerts.map(\.login) == ["Client"])
        #expect(told.quotaAlerts == [QuotaAlert(login: "Client", providerId: "claude", below: 35, left: 4, isBesideStatus: true)])
    }
}
