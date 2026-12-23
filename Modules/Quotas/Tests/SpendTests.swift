import Foundation
import Testing
@testable import Quotas

/// What a part of a day spent: tokens by kind and their cost. It adds up
/// field by field and reads itself in a unit, for a model's line and a
/// project's alike (CANONICAL §5, `Spend`).
@Suite
struct SpendTests {
    private let spend = Spend(inputTokens: 100, outputTokens: 20, cacheCreationTokens: 10,
                              cacheReadTokens: 40, totalTokens: 120, cost: 12)

    @Test func `should add every count and the cost`() {
        let more = Spend(inputTokens: 1, outputTokens: 2, cacheCreationTokens: 3, cacheReadTokens: 4,
                         totalTokens: 3, cost: 0.5)

        #expect(spend + more == Spend(inputTokens: 101, outputTokens: 22, cacheCreationTokens: 13,
                                      cacheReadTokens: 44, totalTokens: 123, cost: 12.5))
    }

    @Test func `should leave what remains of a whole once a part is taken`() {
        let part = Spend(inputTokens: 60, cacheReadTokens: 40, totalTokens: 70, cost: 2)

        #expect(spend - part == Spend(inputTokens: 40, outputTokens: 20, cacheCreationTokens: 10,
                                      totalTokens: 50, cost: 10))
        #expect((spend - spend).isNothing)
    }

    @Test func `should read itself in the unit asked`() {
        #expect(spend.value(in: .cost) == 12)
        #expect(spend.value(in: .tokens) == 120)
        #expect(spend.value(in: .cache) == 50)
    }
}

/// How many model calls a spend took: known, or not, never half known.
@Suite
struct SpendRequestsTests {
    @Test func `should know a sum's calls only when both sides do`() {
        let known = Spend(totalTokens: 10, cost: 2, requests: 4)
        #expect((known + Spend(totalTokens: 1, requests: 1)).requests == 5)
        #expect((known + Spend(totalTokens: 1, requests: nil)).requests == nil)
        #expect((known + .none).requests == 4)
    }

    @Test func `should price a call only when there are any`() {
        #expect(Spend(cost: 2, requests: 4).costPerRequest == 0.5)
        #expect(Spend(cost: 2, requests: 0).costPerRequest == nil)
        #expect(Spend(cost: 2, requests: nil).costPerRequest == nil)
    }

    @Test func `should read a line kept before calls were counted as not knowing them`() throws {
        let kept = #"{"model":"m","inputTokens":1,"outputTokens":2,"cacheCreationTokens":0,"cacheReadTokens":4,"totalTokens":3,"cost":1}"#
        let line = try JSONDecoder().decode(ModelUsageLine.self, from: Data(kept.utf8))
        #expect(line.spend.requests == nil)
        #expect(line.spend.tokensWithCache == 7)
    }

    @Test func `should cut the days the clocks change into 23 and 25 hours`() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Paris"))
        let spring = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 29)))
        let autumn = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 25)))
        #expect(UsageSpan.hours(of: spring, calendar: calendar).count == 23)
        #expect(UsageSpan.hours(of: autumn, calendar: calendar).count == 25)
    }
}
