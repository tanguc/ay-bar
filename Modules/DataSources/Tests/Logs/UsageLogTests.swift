import Foundation
import Quotas
import Testing
@testable import DataSources

/// A usage log, end to end: the files its glob names, read into records,
/// deduplicated and summed into one stat per local day.
@Suite
struct UsageLogTests {
    static let definition = UsageLog.Definition(
        records: UsageLog.Records(
            files: "~/.acme/sessions/**/*.jsonl",
            where: Match(path: "$.kind", equals: .string("reply")),
            at: "$.at",
            id: ["$.reply.id", "$.request"],
            model: "$.reply.model",
            tokens: UsageLog.Tokens(input: "$.reply.usage.in", output: "$.reply.usage.out",
                                    cacheWrite: "$.reply.usage.cacheIn", cacheRead: "$.reply.usage.cacheHit")
        ),
        sessionGap: 1800
    )

    private let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let calendar = DataSources.calendar()
    private let now = Date()

    private func log(_ definition: UsageLog.Definition = Self.definition) -> UsageLog {
        DataSources.makeUsageLog(definition, environment: { _ in nil }, homeDirectory: home, now: { [now] in now })
    }

    private func write(_ lines: [String], to name: String = "project/one.jsonl") throws {
        let url = home.appendingPathComponent(".acme/sessions").appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private func stamp(_ offset: TimeInterval = 0, daysAgo: Int = 0) -> String {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: daysAgo == 0 ? day.addingTimeInterval(offset) : calendar.startOfDay(for: day).addingTimeInterval(43_200 + offset))
    }

    private func line(model: String = "m-medium-2", id: String? = nil, input: Int = 1000, output: Int = 500,
                      cacheRead: Int = 0, at: String) -> String {
        let identity = id.map { #""request":"q_\#($0)","reply":{"id":"r_\#($0)","#  } ?? #""reply":{"#
        return #"{"kind":"reply",\#(identity)"model":"\#(model)","usage":{"in":\#(input),"out":\#(output),"cacheHit":\#(cacheRead)}},"at":"\#(at)"}"#
    }

    private func today() async -> DailyUsageStat { await log().days(last: 1)[0] }

    // MARK: - Calls, hours and minutes

    @Test func `should count each model's calls, a call written twice once`() async throws {
        try write([line(id: "1", at: stamp()), line(id: "1", at: stamp()), line(id: "2", at: stamp()),
                   line(model: "m-large-1", id: "3", at: stamp())])

        let day = await today()

        #expect(day.lines.map(\.model) == ["m-large-1", "m-medium-2"])
        #expect(day.lines.map(\.spend.requests) == [1, 2])
        #expect(day.requests == 3)
    }

    @Test func `should not count calls in a log that keeps one document a session`() async throws {
        let definition = UsageLog.Definition(records: UsageLog.Records(
            files: "~/.acme/sessions/**/*.json", format: .json, at: "$.at", tokens: UsageLog.Tokens(total: "$.tokens")))
        let url = home.appendingPathComponent(".acme/sessions/one.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try #"{"at":"\#(stamp())","tokens":500}"#.write(to: url, atomically: true, encoding: .utf8)

        let day = await log(definition).days(last: 1)[0]

        #expect(day.totalTokens == 500)
        #expect(day.requests == nil)
        #expect(log(definition).follower() == nil)
    }

    @Test func `should cut a day into its hours and an hour into its minutes`() async throws {
        try write([line(id: "1", at: stamp(daysAgo: 1)), line(id: "2", at: stamp(90, daysAgo: 1)),
                   line(id: "3", at: stamp(3600, daysAgo: 1)), line(id: "4", at: stamp())])
        let log = log()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        let day = await log.days(last: 2)[0]

        let hours = await log.spans(in: UsageSpan.hours(of: yesterday, calendar: calendar))
        let busy = hours.filter { !$0.isEmpty }
        let minutes = await log.spans(in: UsageSpan.minutes(of: busy[0].interval.start))

        #expect(busy.map(\.spend.requests) == [2, 1])
        #expect(hours.reduce(Spend.none) { $0 + $1.spend } == day.spend)
        #expect(minutes.count == 60)
        #expect(minutes.filter { !$0.isEmpty }.map(\.interval.start) == [yesterday.addingTimeInterval(43_200),
                                                                          yesterday.addingTimeInterval(43_260)])
    }

    @Test func `should follow what the last five minutes used as the log grows`() async throws {
        try write([line(id: "old", at: stamp(-900)), line(id: "1", at: stamp(-60))])
        let follower = try #require(log().follower())
        #expect(await follower.last(300).spend.requests == 1)

        try write([line(id: "old", at: stamp(-900)), line(id: "1", at: stamp(-60)), line(id: "2", at: stamp(-5)), ""])

        let span = await follower.last(300)
        #expect(span.spend.requests == 2)
        #expect(span.lines.map(\.model) == ["m-medium-2"])
        await follower.forget()
        #expect(await follower.last(300) == span)
    }

    @Test func `should follow a long log's last minutes as a full read counts them`() async throws {
        let older = (0..<9_000).map { line(id: "old\($0)", at: stamp(-20_000 + Double($0) * 2)) }
        let recent = (0..<40).map { line(id: "new\($0)", at: stamp(-200 + Double($0) * 4)) }
        try write(older + recent)
        let interval = DateInterval(start: now.addingTimeInterval(-300), end: now)

        let span = try #require(await log().follower()?.last(300))

        #expect(span.spend.requests == 40)
        #expect(await log().spans(in: [interval]) == [span])
    }

    @Test func `should go back as far as the last minutes reach, past the first bytes it tries`() async throws {
        try write((0..<9_000).map { line(id: "\($0)", at: stamp(-250 + Double($0) * 0.02)) })
        #expect(await log().follower()?.last(300).spend.requests == 9_000)
    }

    @Test func `should show every day of the range, a day with no usage as empty`() async throws {
        try write([line(at: stamp())])
        let days = await log().days(last: 3)
        #expect(days.count == 3)
        #expect(days.map(\.date) == DateRange.last(3, endingOn: now, calendar: calendar).days(in: calendar))
        #expect(days[0].isEmpty && days[1].isEmpty)
        #expect(days[2].totalTokens == 1500)
    }

    @Test func `should count usage on the day it happened`() async throws {
        try write([line(at: stamp()), line(input: 2000, output: 1000, at: stamp(daysAgo: 1))])
        let days = await log().days(last: 2)
        #expect(days[1].totalTokens == 1500)
        #expect(days[0].totalTokens == 3000)
    }

    @Test func `should show every day empty when nothing is logged`() async {
        #expect(await log().days(last: 2).allSatisfy(\.isEmpty))
    }

    @Test func `should count logs in folders at any depth, and only the files that match`() async throws {
        try write([line(at: stamp())], to: "a/b/c/deep.jsonl")
        try write([line(at: stamp())], to: "notes.txt")
        #expect(await today().totalTokens == 1500)
    }

    // MARK: - Written twice, counted once

    @Test func `should count usage written twice in a log once`() async throws {
        let copy = line(id: "1", at: stamp())
        try write([copy, copy, copy])
        #expect(await today().totalTokens == 1500)
    }

    @Test func `should count the last copy of usage written more than once`() async throws {
        try write([line(id: "1", output: 1, at: stamp()), line(id: "1", output: 1, at: stamp(0.1)), line(id: "1", output: 500, at: stamp(0.9))])
        let today = await today()
        #expect(today.outputTokens == 500)
        #expect(today.totalTokens == 1500)
    }

    @Test func `should count usage copied into another log once`() async throws {
        try write([line(id: "1", at: stamp())], to: "p/one.jsonl")
        try write([line(id: "1", at: stamp())], to: "p/two.jsonl")
        #expect(await today().totalTokens == 1500)
    }

    @Test func `should count every distinct entry, and every entry without an identity`() async throws {
        try write([line(id: "1", at: stamp()), line(id: "2", input: 2000, output: 1000, at: stamp()),
                   line(at: stamp()), line(at: stamp())])
        #expect(await today().totalTokens == 7500)
    }

    // MARK: - Cost

    @Test func `should show the cost the log gives, with each entry its own session`() async throws {
        let definition = UsageLog.Definition(
            records: UsageLog.Records(files: "~/.acme/sessions/**/*.jsonl", at: "$.at",
                                      tokens: UsageLog.Tokens(total: "$.tokens"), cost: "$.cost")
        )
        try write([#"{"at":"\#(stamp())","tokens":1234,"cost":0.0123}"#])
        let today = await log(definition).days(last: 1)[0]
        #expect(today.totalCost == Decimal(string: "0.0123"))
        #expect(today.totalTokens == 1234)
        // Without a session gap, each record is a session and no working time is known.
        #expect(today.sessionCount == 1)
        #expect(today.workingTime == 0)
    }

    // MARK: - Sessions

    @Test func `should start another session after a long pause and count working time within each`() async throws {
        let start = calendar.startOfDay(for: now).addingTimeInterval(60)
        guard now.timeIntervalSince(start) > 3 * 3600 else { return } // too early in the day to fit three hours
        let formatter = ISO8601DateFormatter()
        func at(_ minutes: Double) -> String { formatter.string(from: start.addingTimeInterval(minutes * 60)) }
        try write([line(at: at(0)), line(at: at(10)), line(at: at(120)), line(at: at(125))])
        let today = await today()
        #expect(today.sessionCount == 2)
        #expect(today.workingTime == 15 * 60)
    }

    @Test func `should count lines added to a log since last time once each`() async throws {
        try write([line(id: "1", at: stamp())])
        let log = log()
        let before = await log.days(last: 1)[0]
        try write([line(id: "1", at: stamp()), line(id: "2", input: 2000, output: 1000, at: stamp())])
        let after = await log.days(last: 1)[0]
        #expect(before.totalTokens == 1500)
        #expect(after.totalTokens == 4500)
    }

    // MARK: - A log that names the provider on lines of its own

    private static let onAcme = UsageLog.Definition(records: UsageLog.Records(
        files: "~/.acme/sessions/**/*.jsonl", shapes: definition.records.shapes,
        provider: UsageLog.Records.Provider(named: ["$.settings.provider"], is: "acme")), sessionGap: 1800)

    private func provider(_ name: String) -> String { #"{"kind":"settings","settings":{"provider":"\#(name)"}}"# }

    @Test func `should remember the provider for lines added later, after a relaunch too`() async throws {
        let scans = home.appendingPathComponent("scans")
        func launched() -> UsageLog {
            DataSources.makeUsageLog(Self.onAcme, environment: { _ in nil }, homeDirectory: home, scans: scans, now: { [now] in now })
        }
        var lines = [provider("other"), line(id: "1", at: stamp()), ""]
        try write(lines)
        let log = launched()
        #expect(await log.days(last: 1)[0].requests ?? 0 == 0)

        lines.insert(line(id: "2", at: stamp()), at: 2)
        try write(lines)
        #expect(await log.days(last: 1)[0].requests ?? 0 == 0)
        #expect(await launched().days(last: 1)[0].requests ?? 0 == 0)

        lines.insert(contentsOf: [provider("acme"), line(id: "3", at: stamp())], at: 3)
        try write(lines)
        #expect(await launched().days(last: 1)[0].requests == 1)
    }

    /// The follower starts near the end, long after the line that names the provider.
    @Test(arguments: [("acme", 40), ("other", 0)])
    func `should know the provider of a long log's last minutes`(name: String, requests: Int) async throws {
        let older = (0..<9_000).map { line(id: "old\($0)", at: stamp(-20_000 + Double($0) * 2)) }
        let recent = (0..<40).map { line(id: "new\($0)", at: stamp(-200 + Double($0) * 4)) }
        try write([provider(name == "acme" ? "other" : "acme")] + older.prefix(10) + [provider(name)] + older.dropFirst(10) + recent)
        #expect(await log(Self.onAcme).follower()?.last(300).spend.requests ?? 0 == requests)
    }

    @Test func `should keep the days it kept when the provider rule is new`() {
        let before = UsageLog.Definition(records: Self.definition.records, sessionGap: 1800)
        #expect(log(Self.onAcme).fingerprint == log(before).fingerprint)
    }

    // MARK: - The definition

    @Test func `should read the provider rule, and refuse it where no line comes after another`() throws {
        let rule = #""provider": { "named": ["$.p"], "is": "acme" }, "at": "$.at", "tokens": { "total": "$.n" }"#
        func read(_ json: String) throws -> UsageLog.Definition { try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8)) }
        let definition = try read(#"{ "records": { "files": "~/x/*.jsonl", \#(rule) } }"#)
        #expect(definition.records.provider == UsageLog.Records.Provider(named: ["$.p"], is: "acme"))
        #expect(try read(String(decoding: JSONEncoder().encode(definition), as: UTF8.self)) == definition)
        #expect(throws: DecodingError.self) { try read(#"{ "records": { "files": "~/x/*.json", "format": "json", \#(rule) } }"#) }
    }

    @Test func `should read a usage history definition with its defaults, and keep it when written out and read back`() throws {
        let json = #"""
        { "records": { "files": "~/x/*.jsonl", "at": "$.at", "tokens": { "total": "$.n" } }, "sessionGap": 1800 }
        """#
        let definition = try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8))
        #expect(definition.records.source == .files(glob: "~/x/*.jsonl", format: .jsonLines))
        #expect(definition.records.shapes.map(\.id) == [[]])
        #expect(definition.sessionGap == 1800)
        let again = try JSONDecoder().decode(UsageLog.Definition.self, from: JSONEncoder().encode(definition))
        #expect(again == definition)
    }

    // MARK: - The record's project (quota-by-project design §3)

    /// ay-bar's word for where a record was spent: the shape names the
    /// field of the working directory, read like the model.
    @Test func `should attribute each record to the project its log names`() async throws {
        let withDirectory = UsageLog.Definition(
            records: UsageLog.Records(
                files: "~/.acme/sessions/**/*.jsonl",
                where: Match(path: "$.kind", equals: .string("reply")),
                at: "$.at",
                model: "$.reply.model",
                project: "$.dir",
                tokens: UsageLog.Tokens(input: "$.reply.usage.in", output: "$.reply.usage.out")
            )
        )
        try write([#"{"kind":"reply","reply":{"model":"m","usage":{"in":1000,"out":500}},"dir":"/Users/me/code/marron","at":"\#(stamp())"}"#,
                   #"{"kind":"reply","reply":{"model":"m","usage":{"in":100,"out":50}},"dir":"/Users/me/code/api","at":"\#(stamp(60))"}"#,
                   #"{"kind":"reply","reply":{"model":"m","usage":{"in":10,"out":5}},"at":"\#(stamp(120))"}"#])

        let today = await log(withDirectory).days(last: 1)[0]

        #expect(today.projectSplit.map(\.project) == ["api", "marron", ""])
        #expect(today.projectSplit.reduce(0) { $0 + $1.spend.totalTokens } == today.totalTokens)
    }

    @Test func `should keep a definition that names no project exactly as it was written`() throws {
        let json = #"""
        { "records": { "files": "~/x/*.jsonl", "at": "$.at", "model": "$.m", "tokens": { "total": "$.n" } } }
        """#
        let definition = try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8))

        let written = try String(data: JSONEncoder().encode(definition), encoding: .utf8)!

        #expect(!written.contains("project"))
        #expect(written.contains(#""model":"$.m""#))
    }

    @Test func `should read other apps in a usage history with their label and own records`() throws {
        let json = #"""
        { "records": { "files": "~/x/*.jsonl", "at": "$.at", "tokens": { "total": "$.n" } },
          "otherApps": [{ "label": "Desk", "records": { "files": "~/desk.json", "format": "json",
                          "at": { "field": "$.day", "format": "yyyy-MM-dd" }, "tokens": { "total": "$.n" } } }] }
        """#
        let definition = try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8))
        let app = try #require(definition.otherApps?.first)
        #expect(app.label == "Desk")
        #expect(app.definition.records.shapes.map(\.at) == [.formatted(.init(field: "$.day", format: "yyyy-MM-dd"))])
        #expect(app.definition.otherApps == nil)
        #expect(try JSONDecoder().decode(UsageLog.Definition.self, from: JSONEncoder().encode(definition)) == definition)
    }

    @Test func `should keep the login's own usage history unchanged when other apps are added`() {
        let app = UsageLog.OtherApp(label: "Desk", records: UsageLog.Records(files: "~/desk.json", format: .json, at: "$.at"))
        let with = UsageLog.Definition(records: Self.definition.records, sessionGap: Self.definition.sessionGap, otherApps: [app])
        #expect(log(with).fingerprint == log().fingerprint)
    }

    /// A log that writes a record two ways: a reply's usage under it, a side call's at the top.
    private static let twoShapes = #"""
    { "records": { "files": "~/x/*.jsonl",
                   "shapes": [{ "where": { "path": "$.kind", "equals": "reply" }, "at": "$.at", "tokens": { "total": "$.reply.n" } },
                              { "where": { "path": "$.kind", "equals": "side" }, "at": "$.at", "tokens": { "total": "$.n" } }] } }
    """#

    @Test func `should keep a log's shapes when an added account reads it from its own folder`() throws {
        let json = Self.twoShapes.replacingOccurrences(of: "~/x/*.jsonl", with: "{{account.dir}}/*.jsonl")
        let definition = try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8))

        let moved = try #require(try definition.forAccount(["dir": "/tmp/work"]))

        #expect(moved.records.source == .files(glob: "/tmp/work/*.jsonl", format: .jsonLines))
        #expect(moved.records.shapes == definition.records.shapes)
        #expect(moved.records.shapes.count == 2)
    }

    @Test func `should refuse a log that gives a record's fields beside its shapes`() {
        let json = Self.twoShapes.replacingOccurrences(of: #""files": "~/x/*.jsonl","#, with: #""files": "~/x/*.jsonl", "at": "$.at","#)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8)) }
    }

    @Test func `should refuse a shape in a list that has no where`() {
        let json = Self.twoShapes.replacingOccurrences(of: #""where": { "path": "$.kind", "equals": "side" }, "#, with: "")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(UsageLog.Definition.self, from: Data(json.utf8)) }
    }

    @Test func `should count an app's daily total on the day it names, with no cost known`() async throws {
        let app = UsageLog.OtherApp(label: "Desk", records: UsageLog.Records(
            files: "~/desk/today.json", format: .json,
            at: .formatted(.init(field: "$.day", format: "yyyy-MM-dd")), tokens: UsageLog.Tokens(total: "$.n")))
        let url = home.appendingPathComponent("desk/today.json")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = calendar.timeZone
        let yesterday = formatter.string(from: calendar.date(byAdding: .day, value: -1, to: now)!)
        try #"{"day":"\#(yesterday)","n":74422}"#.write(to: url, atomically: true, encoding: .utf8)

        let days = await log(app.definition).days(last: 2)

        #expect(days.map(\.totalTokens) == [74422, 0])
        #expect(log(app.definition).knowsCost == false)
    }
}
