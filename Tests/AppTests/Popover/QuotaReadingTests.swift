// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Domain
import Foundation
import Testing
@testable import AyBar

/// The words and numbers on the popover's cards.
@Suite
struct QuotaReadingTests {
    private let now = Date(timeIntervalSince1970: 1_797_277_380)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    private func quota(_ type: QuotaType = .session, _ left: Double, hours: Double? = nil, window: Double? = nil) -> UsageQuota {
        UsageQuota(percentRemaining: left, quotaType: type, providerId: "claude",
                   resetsAt: hours.map { now.addingTimeInterval($0 * 3600) }, windowDuration: window.map { $0 * 3600 })
    }

    private func read(_ quota: UsageQuota, mode: UsageDisplayMode = .remaining) -> QuotaReading {
        QuotaReading(quota, mode: mode, policy: .absolute, now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
    }

    @Test func `should say when a quota runs out and how early`() {
        let reading = read(quota(.session, 20, hours: 2.5, window: 5))
        #expect(reading.label == "5-hour")
        #expect(reading.longLabel == "5-hour session")
        #expect(reading.value == "20%")
        #expect(reading.status == .warning)
        #expect(reading.isUrgent)
        #expect(reading.outlook == "out in 37 min")
        #expect(reading.reset == "1h52 early")
        #expect(reading.longReset == "Resets in 2h30")
    }

    @Test func `should call a low quota that lasts good news, not urgent`() {
        let reading = read(quota(.weekly, 8, hours: 1, window: 168))
        #expect(reading.status == .critical)
        #expect(reading.outlook == "lasts until reset")
        #expect(reading.longOutlook == "Lasts until reset at current pace")
        #expect(!reading.isUrgent)
        #expect(reading.reset == "resets 1h00")
    }

    @Test func `should say an empty quota is empty and when it is back`() {
        let reading = read(quota(.weekly, 0, hours: 16.05, window: 168))
        #expect(reading.outlook == "empty now")
        #expect(reading.reset == "back in 16h03")
        #expect(reading.longReset == "Back in 16h03")
        #expect(reading.isUrgent)
    }

    @Test func `should say a full window without a reset has not started`() {
        let reading = read(quota(.session, 100, window: 5))
        #expect([reading.outlook, reading.reset] == ["not started", "on first use"])
    }

    @Test func `should invent no outlook for a quota that says nothing about time`() {
        let reading = read(quota(.timeLimit("Monthly"), 60))
        #expect(reading.outlook == nil)
        #expect(reading.reset == nil)
    }

    @Test func `should name a model's week after the model`() {
        #expect(read(quota(.modelSpecific("fable"), 51, hours: 60, window: 168)).label == "Fable weekly")
        #expect(read(quota(.modelSpecific("Claude 7d"), 51, hours: 60, window: 168)).label == "Claude weekly")
        #expect(read(quota(.modelSpecific("Claude 5h"), 51, hours: 3, window: 5)).label == "Claude 5-hour")
        #expect(read(quota(.modelSpecific("Argon Weekly"), 51, hours: 60, window: 168)).label == "Argon weekly")
        #expect(read(quota(.modelSpecific("sonnet"), 51, hours: 3, window: 5)).label == "Sonnet")
    }

    @Test func `should follow the used and pace display modes`() {
        let used = read(quota(.session, 79, hours: 2.5, window: 5), mode: .used)
        #expect(used.value == "21%")
        #expect(used.caption == "used")
        #expect(used.blocks == 21)
        #expect(read(quota(.session, 20, hours: 2.5, window: 5), mode: .pace).outlook == "running hot")
    }

    @Test func `should never round something left down to nothing`() {
        #expect(read(quota(.session, 0.3)).value == "<1%")
    }

    @Test func `should show extra credits as money left of the monthly budget`() {
        let cost = CostUsage(totalCost: Decimal(string: "18.40")!, budget: 50, apiDuration: 0, providerId: "claude", kind: .extraUsage,
                             resetsAt: now.addingTimeInterval(17.5 * 86400))
        let reading = QuotaReading(cost, policy: .absolute, now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(reading.value == "$31.60")
        #expect(reading.caption == "of $50 left")
        #expect(reading.reset == "resets Jan 1")
        #expect(reading.outlook == nil)
        #expect(Int((reading.blocks ?? 0).rounded()) == 63)
    }

    @Test func `should judge an API cost by the person's own budget only when there is one`() {
        let cost = CostUsage(totalCost: 46, apiDuration: 0, providerId: "claude")
        let plain = QuotaReading(cost, policy: .absolute, now: now)
        #expect(plain.value == "$46.00")
        #expect(plain.blocks == nil)
        let judged = QuotaReading(cost, policy: .absolute, budget: 50, now: now)
        #expect(judged.value == "$4.00")
        #expect(judged.status == .critical)
    }

    @Test func `should keep columns in the accounts' order with extra credits last`() {
        let first = [read(quota(.session, 1)), QuotaReading(CostUsage(totalCost: 1, budget: 2, apiDuration: 0, providerId: "claude", kind: .extraUsage), policy: .absolute)]
        let second = [read(quota(.session, 1)), read(quota(.weekly, 1))]
        #expect(QuotaColumn.shared(by: [first, second]).map(\.key) == ["session", "weekly", "extra-credits"])
    }

    @Test(arguments: [(20.0, "<1 min"), (2580, "43 min"), (3900, "1h05"), (216_000, "2d 12h"), (172_800, "2d")])
    func `should write a duration short`(seconds: Double, text: String) {
        #expect(QuotaTime.duration(seconds) == text)
    }

    @Test func `should name the day of a time that is not today's`() {
        #expect(QuotaTime.moment(now, now: now, calendar: calendar) == "20:43 today")
        #expect(QuotaTime.moment(now.addingTimeInterval(-86_400), now: now, calendar: calendar) == "20:43 yesterday")
        #expect(QuotaTime.moment(now.addingTimeInterval(-3 * 86_400), now: now, calendar: calendar, locale: Locale(identifier: "en_US")) == "20:43, Dec 11")
    }
}
