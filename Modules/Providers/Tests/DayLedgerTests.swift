import DataSources
import Foundation
import Providers
import Quotas
import Testing

/// The ledger: a day that has closed is summed once and kept, never read
/// from the logs again; the open days — today, and yesterday until an hour
/// past midnight — are read every time. A change to how the logs read
/// starts it over (daily-usage design §3).
@MainActor
@Suite
struct DayLedgerTests {
    final class Shelf: LedgerStore, @unchecked Sendable {
        var pages: [String: LedgerPage] = [:]
        func load(_ key: String) -> LedgerPage? { pages[key] }
        func save(_ page: LedgerPage, for key: String) { pages[key] = page }
    }

    private let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let calendar = DataSources.calendar()
    private let shelf = Shelf()

    /// Today at `hour` o'clock.
    private func today(at hour: Double) -> Date {
        calendar.startOfDay(for: Date()).addingTimeInterval(hour * 3600)
    }

    private func history(now: Date, cost: String = "$.cost", model: String? = nil) -> UsageHistory {
        let definition = UsageLog.Definition(records: UsageLog.Records(
            files: "~/.acme/*.jsonl", at: "$.at", model: model, tokens: UsageLog.Tokens(total: "$.tokens"), cost: cost))
        let log = DataSources.makeUsageLog(definition, environment: { _ in nil }, homeDirectory: home, now: { now })
        return UsageHistory(log: log, ledger: DayLedger(store: shelf, key: "acme"))
    }

    /// One record per entry, `daysAgo` days before `now`, at noon.
    private func log(_ entries: [(cost: Int, daysAgo: Int)], now: Date) throws {
        let dir = home.appendingPathComponent(".acme")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let lines = entries.map { entry -> String in
            let day = calendar.date(byAdding: .day, value: -entry.daysAgo, to: calendar.startOfDay(for: now))!
            return #"{"at":\#(day.addingTimeInterval(43_200).timeIntervalSince1970),"tokens":1000,"cost":\#(entry.cost)}"#
        }
        try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("log.jsonl"), atomically: true, encoding: .utf8)
    }

    private func forgetLogs() throws {
        try FileManager.default.removeItem(at: home.appendingPathComponent(".acme"))
    }

    @Test func `should keep a closed day's usage after the logs are gone`() async throws {
        let now = today(at: 12)
        try log([(14, 0), (41, 1)], now: now)
        _ = try await history(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        try forgetLogs()
        let days = try await history(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.map(\.totalCost) == [41, 0])
    }

    @Test func `should show today's latest usage every time it is read`() async throws {
        let now = today(at: 12)
        try log([(14, 0)], now: now)
        let history = history(now: now)
        _ = try await history.days(in: .last(2, endingOn: now, calendar: calendar))

        try log([(14, 0), (6, 0)], now: now)
        let days = try await history.days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.last?.totalCost == 20)
    }

    @Test func `should keep reading yesterday from the logs until an hour past midnight`() async throws {
        let now = today(at: 0.5)
        try log([(41, 1)], now: now)
        _ = try await history(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        try forgetLogs()
        let days = try await history(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.first?.totalCost == 0)
    }

    @Test func `should keep thirty closed days from one read and read only today again`() async throws {
        let now = today(at: 12)
        try log((0..<30).map { (cost: $0 + 1, daysAgo: $0) }, now: now)
        let first = try await history(now: now).days(in: .last(30, endingOn: now, calendar: calendar))

        try forgetLogs()
        let again = try await history(now: now).days(in: .last(30, endingOn: now, calendar: calendar))

        #expect(first.stats.count == 30)
        #expect(again.stats.dropLast().map(\.totalCost) == first.stats.dropLast().map(\.totalCost))
        #expect(again.stats.last?.totalCost == 0)
        #expect(shelf.pages["acme"]?.days.count == 29)
    }

    @Test func `should keep a closed day with no usage as an empty day`() async throws {
        let now = today(at: 12)
        _ = try await history(now: now).days(in: .last(3, endingOn: now, calendar: calendar))

        #expect(shelf.pages["acme"]?.days.count == 2)
    }

    @Test func `should read the logs again from scratch when how they are read changes`() async throws {
        let now = today(at: 12)
        try log([(41, 1)], now: now)
        _ = try await history(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        try forgetLogs()
        let days = try await history(now: now, cost: "$.price").days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.first?.totalCost == 0)
    }

    @Test func `should show yesterday's kept usage on the cards after the logs are gone`() async throws {
        let now = today(at: 12)
        try log([(14, 0), (41, 1)], now: now)
        await history(now: now).read()

        try forgetLogs()
        let history = history(now: now)
        await history.read()

        #expect(history.report?.previous.totalCost == 41)
        #expect(history.report?.today.isEmpty == true)
    }

    /// One day, two models with their own costs, logged directly.
    private func logTwoModels(_ now: Date) throws {
        let dir = home.appendingPathComponent(".acme")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        let lines = [
            #"{"at":\#(day.addingTimeInterval(43_200).timeIntervalSince1970),"model":"m-large","input":1000,"output":200,"cost":1.5}"#,
            #"{"at":\#(day.addingTimeInterval(43_600).timeIntervalSince1970),"model":"m-small","input":100,"output":200,"cost":0.25}"#,
        ]
        try lines.joined(separator: "\n").write(to: dir.appendingPathComponent("log.jsonl"), atomically: true, encoding: .utf8)
    }

    /// A log that names its models and their input and output.
    private func modelHistory(now: Date) -> UsageHistory {
        let definition = UsageLog.Definition(records: UsageLog.Records(
            files: "~/.acme/*.jsonl", at: "$.at", model: "$.model",
            tokens: UsageLog.Tokens(input: "$.input", output: "$.output"), cost: "$.cost"))
        let log = DataSources.makeUsageLog(definition, environment: { _ in nil }, homeDirectory: home, now: { now })
        return UsageHistory(log: log, ledger: DayLedger(store: shelf, key: "acme"))
    }

    /// The kept page as an ay-bar from before calls were counted wrote it.
    private func forgetCalls() throws {
        let page = try #require(shelf.pages["acme"])
        let days = page.days.mapValues { day in
            DailyUsageStat(date: day.date, totalCost: day.totalCost, totalTokens: day.totalTokens, workingTime: day.workingTime,
                           sessionCount: day.sessionCount, inputTokens: day.inputTokens, outputTokens: day.outputTokens,
                           lines: day.lines.map {
                               ModelUsageLine(model: $0.model, inputTokens: $0.spend.inputTokens, outputTokens: $0.spend.outputTokens,
                                              totalTokens: $0.spend.totalTokens, cost: $0.spend.cost, requests: nil)
                           })
        }
        shelf.pages["acme"] = LedgerPage(fingerprint: page.fingerprint, days: days)
    }

    @Test func `should count the calls of days kept before calls were counted`() async throws {
        let now = today(at: 12)
        try logTwoModels(now)
        _ = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))
        try forgetCalls()

        let days = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.first?.requests == 2)
    }

    @Test func `should keep an old day whose logs are gone, its calls unknown, and look for them only once`() async throws {
        let now = today(at: 12)
        try logTwoModels(now)
        _ = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))
        try forgetCalls()
        try forgetLogs()

        let days = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.first?.totalCost == 1.75)
        #expect(days.stats.first?.requests == nil)
        #expect(shelf.pages["acme"]?.countsRequests == true)
    }

    @Test func `should lose no kept day when a year is read and the logs only reach back thirty days`() async throws {
        let now = today(at: 12)
        try log((1...60).map { (cost: $0, daysAgo: $0) }, now: now)
        _ = try await history(now: now).days(in: .last(61, endingOn: now, calendar: calendar))
        let kept = try #require(shelf.pages["acme"]?.days)
        #expect(kept.count == 60)

        try log((1..<30).map { (cost: $0, daysAgo: $0) }, now: now)
        let year = try await history(now: now).days(in: .last(365, endingOn: now, calendar: calendar))

        #expect(year.stats.suffix(61).map(\.totalCost) == (0...60).reversed().map { Decimal($0) })
        let after = try #require(shelf.pages["acme"]?.days)
        #expect(after.count == 364)
        #expect(kept.allSatisfy { after[$0.key] == $0.value })
    }

    @Test func `should keep the larger of a kept day and a new read, by cost when the log has no tokens`() async throws {
        let now = today(at: 12)
        let dir = home.appendingPathComponent(".acme")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let day = calendar.date(byAdding: .day, value: -3, to: calendar.startOfDay(for: now))!
        func write(cost: Int) throws {
            try #"{"at":\#(day.addingTimeInterval(43_200).timeIntervalSince1970),"cost":\#(cost)}"#
                .write(to: dir.appendingPathComponent("log.jsonl"), atomically: true, encoding: .utf8)
        }
        try write(cost: 40)
        _ = try await history(now: now).days(in: .last(4, endingOn: now, calendar: calendar))

        try write(cost: 7)
        #expect(try await history(now: now).days(in: .last(10, endingOn: now, calendar: calendar)).stats.map(\.totalCost).max() == 40)
        try write(cost: 50)
        #expect(try await history(now: now).days(in: .last(20, endingOn: now, calendar: calendar)).stats.map(\.totalCost).max() == 50)
    }

    @Test func `should keep a closed day's per-model lines after the logs are gone`() async throws {
        let now = today(at: 12)
        try logTwoModels(now)
        _ = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        try forgetLogs()
        let days = try await modelHistory(now: now).days(in: .last(2, endingOn: now, calendar: calendar))

        #expect(days.stats.first?.lines == [
            ModelUsageLine(model: "m-large", inputTokens: 1000, outputTokens: 200, totalTokens: 1200, cost: 1.5, requests: 1),
            ModelUsageLine(model: "m-small", inputTokens: 100, outputTokens: 200, totalTokens: 300, cost: 0.25, requests: 1),
        ])
    }
}
