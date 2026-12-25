// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
@testable import GatewayUsage
import Quotas
import Testing

@MainActor @Suite(.serialized) struct AccountsUsageTests {
    private final class Clock: @unchecked Sendable {
        var now = day("2026-01-02").addingTimeInterval(12 * 3600)
    }
    private let clock = Clock()

    private func gateways() -> UsageGateways {
        var pace = LiveUsage.Pace()
        pace.first = .milliseconds(20)
        pace.linger = .milliseconds(20)
        return UsageGateways(calendar: { paris }, pace: pace, now: { [clock] in clock.now })
    }

    private func member(_ id: String, _ account: UsageMember.Account, _ gateway: StubGateway, _ key: KeyFile) -> UsageMember {
        let at = UsageGateway(address: gateway.address, keyFile: key.path)
        return UsageMember(id: id, account: account) { at }
    }

    /// Answers a question about days with `tokens` each day
    private nonisolated static func days(_ url: URLComponents, _ tokens: Int, zone: String = "Europe/Paris", access: String = "all") -> StubGateway.Answer {
        let items = Dictionary(url.queryItems?.map { ($0.name, $0.value ?? "") } ?? [], uniquingKeysWith: { first, _ in first })
        let range = DateRange(first: day(items["from"]!), last: day(items["to"]!), calendar: paris)
        let names = range.days(in: paris).map { UsageQuestion.day($0, paris) }
        return .json(Wire.answer(names, ["claude-opus-5-6": names.map { _ in tokens }], access: access, zone: zone))
    }

    @Test func `asks one question for several accounts and adds nothing up itself`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { Self.days($0, 7) }
        let all = gateways().usage(of: [member("claude", .ref("aa"), gateway, key), member("copilot", .ref("bb"), gateway, key)])
        await all.readWeek()
        #expect(all.report?.today.totalTokens == 7)
        #expect(all.report?.previous.date == day("2026-01-01"))
        #expect(gateway.requests("/v1/usage/stats").count == 1)
        #expect(gateway.requests("/v1/usage/stats")[0].filter { $0.name == "account" }.compactMap(\.value) == ["sha256:aa", "sha256:bb"])
    }

    @Test func `adds the answers of two gateways, day by day`() async throws {
        let key = try KeyFile()
        let home = try await StubGateway { Self.days($0, 7) }
        let work = try await StubGateway { Self.days($0, 5) }
        let all = gateways().usage(of: [member("a", .ref("aa"), home, key), member("b", .ref("bb"), work, key)])
        await all.readMonth()
        #expect(all.month?.stats.count == 30)
        #expect(all.month?.stats.allSatisfy { $0.totalTokens == 12 } == true)
    }

    @Test func `finds a provider key by its host before it asks`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            guard url.queryItems?.contains(where: { $0.name == "upstream_host" }) == true else { return Self.days(url, 3) }
            return .json(#"{"timezone":"UTC","access":"all","totals":{},"groups":[{"account_ref":"cc","upstream_host":"api.acme.test","requests":1}]}"#)
        }
        let usage = gateways().usage(of: [member("nano", .host("api.acme.test"), gateway, key)])
        await usage.readWeek()
        #expect(usage.report?.today.totalTokens == 3)
        #expect(gateway.requests("/v1/usage/stats").last?.first { $0.name == "account" }?.value == "sha256:cc")
    }

    @Test func `a host nobody used shows nothing used, not everything there is`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { _ in .json(#"{"timezone":"UTC","access":"all","totals":{},"groups":[]}"#) }
        let usage = gateways().usage(of: [member("nano", .host("api.acme.test"), gateway, key)])
        await usage.readMonth()
        #expect(usage.problem == nil)
        #expect(usage.month?.isEmpty == true)
        #expect(gateway.requests("/v1/usage/stats").count == 1)
    }

    @Test func `a provider key without any gateway has nothing to explain`() async throws {
        let gateway = try await StubGateway { _ in .hangUp }
        let none = UsageGateway(address: gateway.address, keyFile: "/nowhere/gateway.json")
        let gateways = gateways()
        let byHost = gateways.usage(of: [UsageMember(id: "nano", account: .host("api.acme.test")) { none }])
        await byHost.read()
        #expect(byHost.problem == nil)
        #expect(byHost.month?.isEmpty == true)
        let byRef = gateways.usage(of: [UsageMember(id: "a", account: .ref("aa")) { none }])
        await byRef.read()
        #expect(byRef.problem == .noKey)
        #expect(byRef.month == nil)
    }

    @Test func `a key without access says so`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            url.queryItems?.contains { $0.name == "upstream_host" } == true
                ? .json(#"{"timezone":"UTC","access":"own","totals":{},"groups":[]}"#) : Self.days(url, 0, access: "own")
        }
        let gateways = gateways()
        let byRef = gateways.usage(of: [member("a", .ref("aa"), gateway, key)])
        await byRef.readWeek()
        #expect(byRef.isOwnOnly)
        #expect(byRef.problem == nil)
        let byHost = gateways.usage(of: [member("nano", .host("api.acme.test"), gateway, key)])
        await byHost.readWeek()
        #expect(byHost.isOwnOnly)
        #expect(byHost.problem == .notAllowed)
    }

    @Test func `keeps the last numbers and their time when the gateway stops answering`() async throws {
        let key = try KeyFile()
        final class Down: @unchecked Sendable { var isDown = false }
        let down = Down()
        let gateway = try await StubGateway { down.isDown ? .hangUp : Self.days($0, 7) }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readWeek()
        let read = clock.now
        down.isDown = true
        clock.now += 60
        await usage.readWeek()
        #expect(usage.problem == .notReachable)
        #expect(usage.report?.today.totalTokens == 7)
        #expect(usage.readAt == read)
        down.isDown = false
        await usage.readWeek()
        #expect(usage.problem == nil)
    }

    @Test func `says when the days of a month are the gateway's own`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { Self.days($0, 7, zone: "UTC") }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readMonth()
        #expect(usage.otherZone == "UTC")
    }

    @Test(arguments: [("CET", "+01:00", nil as String?), ("CET", "+00:00", "CET"), ("UTC", "+00:00", "UTC")])
    func `knows its own zone by the offset when the gateway's has another name`(_ zone: String, _ offset: String, _ other: String?) async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            guard case .json(let body, _) = Self.days(url, 7, zone: zone) else { return .hangUp }
            return .json(#"{"utc_offset":"\#(offset)","recording":false,"# + body.dropFirst())
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readMonth()
        #expect(usage.month != nil)
        #expect(usage.otherZone == other)
        #expect(usage.isNotCounted)
    }

    @Test func `today follows the stream, against a yesterday that is always the day before`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            url.path == "/v1/usage/live" ? .stream([Wire.event(accounts: [Wire.account("aa", 20)])]) : Self.days(url, 7)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        await usage.readWeek()
        #expect(await eventually { usage.report?.today.inputTokens == 20 })
        #expect(usage.report?.previous.totalTokens == 7)
        gateway.send(Wire.event(full: false, accounts: [Wire.account("aa", 25)]))
        #expect(await eventually { usage.report?.today.inputTokens == 25 })

        clock.now = day("2026-01-03").addingTimeInterval(1)
        gateway.send(Wire.event(day: "2026-01-03", accounts: [Wire.account("aa", 1)]))
        #expect(await eventually { usage.day == day("2026-01-03") })
        let after = try #require(usage.report)
        #expect((after.today.date, after.today.inputTokens) == (day("2026-01-03"), 1))
        #expect((after.previous.date, after.previous.inputTokens) == (day("2026-01-02"), 25))
        // the gateway's own numbers for the day that ended
        await usage.readWeek()
        #expect(usage.report?.previous.totalTokens == 7)
        #expect(usage.report?.today.inputTokens == 1)
    }

    @Test func `says at once when the key may see only its own usage`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            url.path == "/v1/usage/live" ? .stream([Wire.event(accounts: [Wire.account("aa", 20)])]) : Self.days(url, 7)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        await usage.readWeek()
        #expect(await eventually { usage.day != nil })
        #expect(!usage.isOwnOnly)
        gateway.send(Wire.event(access: "own"))
        #expect(await eventually { usage.isOwnOnly })
        gateway.send(Wire.event(accounts: [Wire.account("aa", 20)]))
        #expect(await eventually { !usage.isOwnOnly })
    }

    @Test func `the same accounts are one object, and their set is on the stream`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { _ in .stream([Wire.event()]) }
        let gateways = gateways()
        let (a, b) = (member("a", .ref("aa"), gateway, key), member("b", .ref("bb"), gateway, key))
        #expect(gateways.usage(of: [a, b]) === gateways.usage(of: [b, a]))
        gateways.show([[a, b], [a], [b]])
        let holds = gateways.usage(of: [a]).hold()
        defer { holds.forEach { $0.release() } }
        #expect(await eventually { gateway.requests("/v1/usage/live").count == 1 })
        #expect(gateway.requests("/v1/usage/live")[0].filter { $0.name == "set" }.count == 1)
    }

    @Test func `a login that moved to another account starts with that account's numbers`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            Self.days(url, url.queryItems?.contains { $0.value == "sha256:bb" } == true ? 5 : 7)
        }
        let gateways = gateways()
        let other = gateways.usage(of: [member("codex", .ref("cc"), gateway, key)])
        let before = gateways.usage(of: [member("claude", .ref("aa"), gateway, key)])
        let sum = before.with([other])
        await before.readWeek()
        await sum.readWeek()
        let after = gateways.usage(of: [member("claude", .ref("bb"), gateway, key)])
        #expect(after !== before)
        #expect(after.report == nil)
        #expect(after.with([other]) !== sum)
        await after.readWeek()
        #expect(after.report?.today.totalTokens == 5)
        #expect(gateway.requests("/v1/usage/stats").last?.first { $0.name == "account" }?.value == "sha256:bb")
    }

    @Test func `the stream asks for the sum of the new account once a login moved`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { _ in .stream([Wire.event()]) }
        let gateways = gateways()
        let b = member("b", .ref("bb"), gateway, key)
        for ref in ["aa", "cc"] {
            let holds = gateways.usage(of: [member("a", .ref(ref), gateway, key), b]).hold()
            defer { holds.forEach { $0.release() } }
            #expect(await eventually {
                gateway.requests("/v1/usage/live").last?.contains { $0.name == "set" && $0.value == "\(UsageSet([ref, "bb"]).name):\(UsageSet([ref, "bb"]).refs.joined(separator: ","))" } == true
            })
        }
    }

    @Test func `asks once more for what failed when the stream is there`() async throws {
        let key = try KeyFile()
        final class Down: @unchecked Sendable { var isDown = true }
        let down = Down()
        let gateway = try await StubGateway { url in
            if url.path == "/v1/usage/live" { return .stream([Wire.event(accounts: [Wire.account("aa", 20)])]) }
            return down.isDown ? .hangUp : Self.days(url, 7)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.read()
        #expect(usage.problem == .notReachable)
        let asked = gateway.requests("/v1/usage/stats").count
        down.isDown = false
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        #expect(await eventually { usage.problem == nil && usage.week != nil && usage.month != nil })
        #expect(gateway.requests("/v1/usage/stats").count == asked + 2)
    }

    @Test func `a question that fails while the stream is there is asked once more, not for ever`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            url.path == "/v1/usage/live" ? .stream([Wire.event(accounts: [Wire.account("aa", 20)])]) : .json("{}", status: 503)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        #expect(await eventually { usage.day != nil })
        await usage.readWeek()
        #expect(await eventually { gateway.requests("/v1/usage/stats").count == 2 })
        try await Task.sleep(for: .milliseconds(200))
        #expect(gateway.requests("/v1/usage/stats").count == 2)
        #expect(usage.problem != nil)
    }

    @Test func `the last minutes are only there while the stream is`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { _ in .stream([Wire.event(accounts: [Wire.account("aa", 20, recent: 4)])]) }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        let holds = usage.hold()
        #expect(await eventually { usage.recent(until: .now)?.first?.isEmpty == false })
        holds.forEach { $0.release() }
        #expect(await eventually { gateway.openStreams == 0 })
        #expect(await eventually { usage.recent(until: .now) == nil })
    }

    @Test func `today is the newer day of the stream and the answer`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            url.path == "/v1/usage/live" ? .stream([Wire.event(day: "2026-01-05", accounts: [Wire.account("aa", 20)])]) : Self.days(url, 7)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readWeek()
        #expect(usage.today?.totalTokens == 7)
        // three days later the notch opens, which asks for no past days
        clock.now = day("2026-01-05").addingTimeInterval(3600)
        #expect(usage.today == nil)
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        #expect(await eventually { usage.day == day("2026-01-05") })
        #expect(usage.today?.date == day("2026-01-05"))
        #expect(usage.today?.inputTokens == 20)
    }

    @Test func `an answer from before the gateway went silent neither clears that nor counts as new`() async throws {
        let key = try KeyFile()
        final class Down: @unchecked Sendable { var isDown = false }
        let down = Down()
        let gateway = try await StubGateway { down.isDown ? .hangUp : Self.days($0, 7) }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readWeek()
        await usage.readYear()
        let read = clock.now
        down.isDown = true
        clock.now += 60
        await usage.readWeek()
        await usage.readYear()
        #expect(usage.problem == .notReachable)
        #expect(usage.readAt == read)
    }

    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .islamicUmmAlQura])
    func `asks for and reads the same days with any calendar`(_ identifier: Calendar.Identifier) async throws {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = paris.timeZone
        #expect(UsageQuestion.day(day("2026-01-02"), calendar) == "2026-01-02")
        #expect(UsageQuestion.date(ofDay: "2026-01-02", calendar) == day("2026-01-02"))
        let key = try KeyFile()
        let gateway = try await StubGateway { Self.days($0, 7) }
        let gateways = UsageGateways(calendar: { [calendar] in calendar }, now: { [clock] in clock.now })
        let usage = gateways.usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.read()
        #expect(usage.problem == nil)
        #expect(usage.month?.stats.map(\.date) == DateRange.last(30, endingOn: clock.now, calendar: paris).days(in: paris))
        #expect(gateway.requests("/v1/usage/stats").allSatisfy { $0.contains(URLQueryItem(name: "to", value: "2026-01-02")) })
    }

    @Test func `numbers from before the screen opened are old until the first answer`() async throws {
        let key = try KeyFile()
        final class Quiet: @unchecked Sendable { var isQuiet = false }
        let quiet = Quiet()
        let gateway = try await StubGateway { url in
            url.path == "/v1/usage/live" ? .stream(quiet.isQuiet ? [": hello\n\n"] : [Wire.event(accounts: [Wire.account("aa", 20)])]) : Self.days(url, 7)
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        let first = usage.hold()
        // nothing on show yet, so nothing is old
        #expect(!usage.isBehind)
        #expect(await eventually { usage.day != nil })
        first.forEach { $0.release() }
        #expect(await eventually { gateway.openStreams == 0 })
        #expect(!usage.isBehind)

        quiet.isQuiet = true
        clock.now += 3600
        let second = usage.hold()
        defer { second.forEach { $0.release() } }
        #expect(usage.isBehind)
        #expect(await eventually { gateway.openStreams == 1 })
        #expect(usage.isBehind)
        gateway.send(Wire.event(accounts: [Wire.account("aa", 21)]))
        #expect(await eventually { !usage.isBehind })
    }

    @Test func `the answer of the week makes numbers new too`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in url.path == "/v1/usage/live" ? .stream([": hello\n\n"]) : Self.days(url, 7) }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readWeek()
        clock.now += 3600
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        #expect(usage.isBehind)
        await usage.readWeek()
        #expect(!usage.isBehind)
    }

    @Test func `counts what has no known price with the day and its models`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway { url in
            guard case .json(let body, _) = Self.days(url, 7) else { return .hangUp }
            let zeros = "[0,0,0,0,0,0,0]", ones = "[1,1,1,1,1,1,1]"
            return .json(body.replacingOccurrences(of: #""unpriced_requests":\#(zeros.replacingOccurrences(of: ",", with: ", "))"#, with: #""unpriced_requests":\#(ones)"#)
                .replacingOccurrences(of: "\"7.100000\"", with: "\"0.000000\""))
        }
        let usage = gateways().usage(of: [member("a", .ref("aa"), gateway, key)])
        await usage.readWeek()
        #expect(usage.report?.today.unpriced == 1)
        #expect(usage.report?.today.spend.isCostUnknown == true)
        #expect(usage.report?.today.lines.first?.spend.isCostUnknown == true)
    }

    /// The popover as it opens: the stream, and the days of 20 accounts and
    /// their sum, over loopback with 20 ms added for the way home and back.
    @Test func `fresh numbers after a click`() async throws {
        let key = try KeyFile()
        let gateway = try await StubGateway(wait: 0.02) { url in
            url.path == "/v1/usage/live" ? .stream([Wire.event(accounts: (0..<20).map { Wire.account("r\($0)", 20) })]) : Self.days(url, 7)
        }
        var times: [Duration] = []
        for _ in 0..<30 {
            let gateways = gateways()
            let accounts = (0..<20).map { gateways.usage(of: [member("a\($0)", .ref("r\($0)"), gateway, key)]) }
            let all = gateways.usage(of: accounts.flatMap(\.members))
            let start = ContinuousClock.now
            let holds = accounts[0].hold()
            async let whole: Void = all.read()
            await withTaskGroup(of: Void.self) { group in
                for account in accounts { group.addTask { await account.read() } }
            }
            await whole
            _ = await eventually { accounts[0].day != nil }
            times.append(ContinuousClock.now - start)
            holds.forEach { $0.release() }
        }
        times.sort()
        print("MEASURE click to fresh numbers, 42 questions and the stream, 30 times: median", times[15], "95th", times[28], "most", times[29])
        #expect(times[15] < .seconds(2))
    }
}
