import Domain
import Foundation
import Testing
@testable import AyBar

/// The words a quota line prints, on the ring card and the *Bars* page alike.
@Suite
struct QuotaLineTextTests {
    @Test
    func `should name a quota by its compact title`() {
        let quota = UsageQuota(percentRemaining: 62, quotaType: .timeLimit("Premium requests"), providerId: "x")
        #expect(QuotaLineText.title(quota) == "Premium requests")
    }

    @Test
    func `should put the login first when lines need telling apart`() {
        let quota = UsageQuota(percentRemaining: 62, quotaType: .session, providerId: "x")
        #expect(QuotaLineText.title(quota, login: "a@b.com", shown: { $0 }) == "a@b.com · Session")
    }

    @Test
    func `should read a percentage in the display mode asked`() {
        let quota = UsageQuota(percentRemaining: 62, quotaType: .session, providerId: "x")
        #expect(QuotaLineText.value(quota, mode: .remaining) == "62%")
        #expect(QuotaLineText.value(quota, mode: .used) == "38%")
    }

    @Test
    func `should read a balance as its amount, with no percentage`() {
        let quota = UsageQuota(left: .money(Money(Decimal(string: "7.5")!, currency: "USD"), of: nil),
                               quotaType: .timeLimit("Balance"), providerId: "x")
        #expect(QuotaLineText.value(quota, mode: .remaining) == "$7.50")
    }

    @Test(arguments: [(2.0, "2h 00m"), (2.25, "2h 15m"), (0.75, "45m"), (24, "1d 0h"), (49, "2d 1h"), (0, "soon"), (-1, "soon")])
    func `should say when a quota resets in the few words a bar has room for`(hours: Double, text: String) {
        // 20 seconds more, so the minute can't turn while the test runs
        let quota = UsageQuota(percentRemaining: 50, quotaType: .session, providerId: "x",
                               resetsAt: Date().addingTimeInterval(hours * 3600 + 20), windowDuration: 5 * 3600)
        #expect(QuotaLineText.shortReset(quota) == text)
    }

    @Test func `should keep what a tool says about its reset, without the word the column stands for`() {
        let quota = { UsageQuota(percentRemaining: 50, quotaType: .session, providerId: "x", resetText: $0) }
        #expect(QuotaLineText.shortReset(quota("Resets in 2h 15m")) == "2h 15m")
        #expect(QuotaLineText.shortReset(quota("Resets 3pm")) == "3pm")
        #expect(QuotaLineText.shortReset(quota(nil)) == nil)
    }

    @Test func `should write each level in the popover's own words, not in capitals`() {
        #expect([QuotaStatus.healthy, .warning, .critical, .depleted].map(\.badgeText) == ["Enough left", "Running low", "Almost empty", "Empty"])
        #expect([ProviderBadgeState.notSetUp, .unavailable, .paused, .awaitingData].map(\.badgeText)
            == ["Not set up", "Unavailable", "Paused", "No data"])
    }
}
