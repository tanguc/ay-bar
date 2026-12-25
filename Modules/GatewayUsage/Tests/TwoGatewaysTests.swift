// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
@testable import GatewayUsage
import Quotas
import Testing

/// One login that is used through two gateways, each with its own copy of it.
@MainActor @Suite(.serialized) struct TwoGatewaysTests {
    private final class Clock: @unchecked Sendable {
        var now = day("2026-01-02").addingTimeInterval(12 * 3600)
    }

    /// A gateway whose answers a test can change
    private final class Mood: @unchecked Sendable {
        var tokens: Int
        var isDown = false
        var isRefusing = false
        var isHanging = false
        init(_ tokens: Int) { self.tokens = tokens }

        func answer(_ url: URLComponents) -> StubGateway.Answer {
            if isDown { return .hangUp }
            if isHanging { return .stream([]) }
            if isRefusing { return .json(#"{"error":"no"}"#, status: 401) }
            if url.path == "/v1/usage/live" { return .stream([Wire.event(accounts: [Wire.account("aa", tokens, recent: tokens)])]) }
            let items = Dictionary(url.queryItems?.map { ($0.name, $0.value ?? "") } ?? [], uniquingKeysWith: { first, _ in first })
            if items["bucket"] == "hour" { return .json(Wire.answer(["2026-01-02T10:00:00Z"], ["claude-opus-5-6": [tokens]])) }
            let names = DateRange(first: day(items["from"]!), last: day(items["to"]!), calendar: paris).days(in: paris).map { UsageQuestion.day($0, paris) }
            return .json(Wire.answer(names, ["claude-opus-5-6": names.map { _ in tokens }]))
        }
    }

    private let clock = Clock()
    private let first = Mood(7)
    private let second = Mood(5)
    private let home: StubGateway, work: StubGateway
    private let homeKey: KeyFile, workKey: KeyFile
    private let gateways: UsageGateways

    init() async throws {
        home = try await StubGateway { [first] in first.answer($0) }
        work = try await StubGateway { [second] in second.answer($0) }
        homeKey = try KeyFile(#"{"api_key":"home-key"}"#)
        workKey = try KeyFile(#"{"api_key":"work-key"}"#)
        var pace = LiveUsage.Pace()
        pace.first = .milliseconds(20)
        pace.linger = .milliseconds(20)
        gateways = UsageGateways(calendar: { paris }, pace: pace, now: { [clock] in clock.now })
    }

    private func login(_ ref: String = "aa", there: String = "aa", id: String = "claude", others: [UsageMember.Other]? = nil) -> UsageMember {
        let at = UsageGateway(address: home.address, keyFile: homeKey.path)
        return UsageMember(id: id, account: .ref(ref), others: others ?? [.init(UsageGateway(address: work.address, keyFile: workKey.path), .ref(there))]) { at }
    }

    private func name(_ gateway: StubGateway) -> String { String(gateway.address.dropFirst("http://".count)) }
    private func accounts(_ gateway: StubGateway) -> Set<String> {
        Set(gateway.requests("/v1/usage/stats").flatMap { $0 }.filter { $0.name == "account" }.compactMap(\.value))
    }

    @Test func `adds up both answers of one login, the same account on both`() async throws {
        let usage = gateways.usage(of: [login()])
        await usage.read()
        await usage.readYear()
        for days in [usage.week, usage.month, usage.year] {
            #expect(days?.stats.allSatisfy { $0.totalTokens == 12 } == true)
            #expect(days?.missing == [])
        }
        #expect(usage.report?.today.totalTokens == 12)
        #expect(usage.report?.previous.totalTokens == 12)
        #expect(usage.usedGateways.sorted() == [name(home), name(work)].sorted())
        #expect(usage.gaps.isEmpty)
        #expect(try await usage.days(in: .last(3, endingOn: clock.now, calendar: paris)).stats.map(\.totalTokens) == [12, 12, 12])
        #expect(home.lastKey?.contains("home-key") == true)
        #expect(work.lastKey?.contains("work-key") == true)
    }

    @Test func `asks each gateway for the account's own name there`() async throws {
        await gateways.usage(of: [login(there: "bb")]).readWeek()
        #expect(accounts(home) == ["sha256:aa"])
        #expect(accounts(work) == ["sha256:bb"])
    }

    @Test func `one that is down hides nothing of the other and is named`() async throws {
        second.isDown = true
        let usage = gateways.usage(of: [login()])
        await usage.read()
        #expect(usage.report?.today.totalTokens == 7)
        #expect(usage.month?.stats.last?.totalTokens == 7)
        #expect(usage.month?.missing == [name(work)])
        #expect(usage.problem == nil)
        #expect(usage.gaps == [UsageGap(gateway: name(work), problem: .notReachable, since: nil)])
        #expect(try await usage.days(in: .last(2, endingOn: clock.now, calendar: paris)).missing == [name(work)])

        second.isDown = false
        await usage.read()
        #expect(usage.gaps.isEmpty)
        #expect(usage.month?.stats.last?.totalTokens == 12)
        #expect(usage.month?.missing == [])
    }

    @Test func `the last numbers of one that went down stay in the total, with their time`() async throws {
        let usage = gateways.usage(of: [login()])
        await usage.read()
        let read = clock.now
        first.tokens = 9
        second.isDown = true
        clock.now += 60
        await usage.read()
        #expect(usage.month?.stats.last?.totalTokens == 14)
        #expect(usage.report?.today.totalTokens == 14)
        #expect(usage.gaps == [UsageGap(gateway: name(work), problem: .notReachable, since: read)])

        // yesterday's last numbers are no numbers of today
        clock.now += 86_400
        await usage.read()
        #expect(usage.month?.stats.last?.totalTokens == 9)
        #expect(usage.gaps == [UsageGap(gateway: name(work), problem: .notReachable, since: nil)])
    }

    @Test func `one that refuses the key is named with its reason`() async throws {
        second.isRefusing = true
        let usage = gateways.usage(of: [login()])
        await usage.read()
        #expect(usage.month?.stats.last?.totalTokens == 7)
        #expect(usage.gaps == [UsageGap(gateway: name(work), problem: .keyRefused, since: nil)])

        first.isDown = true
        clock.now += 60
        await usage.read()
        #expect(usage.problem != nil)
        #expect(usage.gaps.isEmpty)
        #expect(usage.month?.stats.last?.totalTokens == 7)
        await #expect(throws: UsageProblem.self) { try await usage.days(in: .last(2, endingOn: clock.now, calendar: paris)) }
    }

    @Test func `one that never answers holds up neither the numbers nor the next question`() async throws {
        second.isHanging = true
        let usage = gateways.usage(of: [login()])
        let reading = Task { await usage.readMonth() }
        #expect(await eventually(within: .seconds(2)) { usage.month?.stats.last?.totalTokens == 7 })
        #expect(await eventually(within: .seconds(6)) { usage.gaps.map(\.gateway) == [name(work)] })
        reading.cancel()

        second.isHanging = false
        second.isDown = true
        _ = try await usage.days(in: .last(2, endingOn: clock.now, calendar: paris))
        let asked = work.requests("/v1/usage/stats").count
        let next = try await usage.days(in: .last(4, endingOn: clock.now, calendar: paris))
        #expect(next.missing == [name(work)])
        #expect(work.requests("/v1/usage/stats").count == asked)
    }

    @Test func `hours of one gateway stand when the other has none`() async throws {
        let usage = gateways.usage(of: [login()])
        let today = day("2026-01-02")
        #expect(try await usage.hours(of: today).map(\.lines.first?.spend.inputTokens) == [12])
        #expect(usage.detailGaps.isEmpty)
        second.isDown = true
        clock.now += 60
        #expect(try await usage.hours(of: today).map(\.lines.first?.spend.inputTokens) == [7])
        #expect(usage.detailGaps == [UsageGap(gateway: name(work), problem: .notReachable, since: nil)])
        first.isDown = true
        clock.now += 60
        await #expect(throws: UsageProblem.notReachable) { try await usage.hours(of: today) }
    }

    @Test func `follows both streams, and keeps the last of one that is lost`() async throws {
        let usage = gateways.usage(of: [login()])
        await usage.readWeek()
        clock.now += 1
        let holds = usage.hold()
        defer { holds.forEach { $0.release() } }
        #expect(holds.count == 2)
        #expect(await eventually { usage.today?.inputTokens == 12 && usage.recent(until: clock.now)?.count == 2 })
        work.send(Wire.event(full: false, accounts: [Wire.account("aa", 20)]))
        #expect(await eventually { usage.today?.inputTokens == 27 })
        home.send(Wire.event(full: false, accounts: [Wire.account("aa", 10)]))
        #expect(await eventually { usage.today?.inputTokens == 30 })

        second.isDown = true
        work.dropStreams()
        #expect(await eventually { usage.gaps.map(\.gateway) == [name(work)] && usage.gaps.first?.since != nil })
        #expect(usage.today?.inputTokens == 30)
        #expect(!usage.isBehind)
        home.send(Wire.event(full: false, accounts: [Wire.account("aa", 11)]))
        #expect(await eventually { usage.today?.inputTokens == 31 })
    }

    @Test func `a login linked to another account shows nothing of the old one`() async throws {
        let before = gateways.usage(of: [login()])
        await before.read()
        let after = gateways.usage(of: [login("cc", there: "cc")])
        #expect(after !== before)
        #expect(after.month == nil)
        #expect(after.today == nil)
        await after.read()
        #expect(accounts(work) == ["sha256:aa", "sha256:cc"])
        // the same login without the other gateway is another sum too
        #expect(gateways.usage(of: [login(others: [])]) !== before)
    }

    @Test func `an address named twice counts once`() async throws {
        let port = home.address.split(separator: ":").last!
        let again = ["http://localhost:\(port)/", home.address + "//", " HTTP://127.0.0.1:\(port)"].map {
            UsageMember.Other(UsageGateway(address: $0, keyFile: workKey.path), .ref("aa"))
        }
        let usage = gateways.usage(of: [login(others: again)])
        await usage.read()
        #expect(usage.month?.stats.last?.totalTokens == 7)
        #expect(usage.hold().map { $0.release() }.count == 1)
        #expect(home.lastKey?.contains("home-key") == true)
    }

    @Test func `every login's page asks each gateway once for its set`() async throws {
        let there = UsageGateway(address: work.address, keyFile: workKey.path)
        let other = UsageMember(id: "copilot", account: .ref("dd")) { there }
        let all = gateways.usage(of: [login(there: "bb")]).with([gateways.usage(of: [other])])
        await all.readWeek()
        #expect(home.requests("/v1/usage/stats").count == 1)
        #expect(work.requests("/v1/usage/stats").count == 1)
        #expect(accounts(work) == ["sha256:bb", "sha256:dd"])
        #expect(all.week?.stats.last?.totalTokens == 12)
    }

    @Test func `without a key file it says so, and sends no other key there`() async throws {
        let usage = gateways.usage(of: [login(others: [.init(UsageGateway(address: work.address, keyFile: ""), .ref("aa"))])])
        await usage.read()
        #expect(usage.month?.stats.last?.totalTokens == 7)
        #expect(usage.gaps == [UsageGap(gateway: name(work), problem: .noKey, since: nil)])
        #expect(work.requests("/v1/usage/stats").isEmpty)
    }
}
