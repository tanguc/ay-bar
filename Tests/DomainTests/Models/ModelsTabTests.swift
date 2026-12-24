// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Quotas
import Testing
@testable import Domain

/// Two weeks of made-up accounts: Client is nearly out, Work has room, Personal
/// is on a small plan that never used Opus or Fable.
private enum Sample {
    static let now = Date(timeIntervalSince1970: 1_765_741_380)

    static func quota(_ type: QuotaType, _ left: Double, resetsIn hours: Double, window: Double) -> UsageQuota {
        UsageQuota(percentRemaining: left, quotaType: type, providerId: "claude",
                   resetsAt: now.addingTimeInterval(hours * 3600), windowDuration: window * 3600)
    }

    static let client = AccountLimits(name: "Client", quotas: [
        quota(.session, 21, resetsIn: 1.8, window: 5), quota(.weekly, 5, resetsIn: 16, window: 168),
        quota(.modelSpecific("fable"), 0, resetsIn: 16.05, window: 168),
    ], models: ["Opus 5.5", "Fable 5.2"])
    static let work = AccountLimits(name: "Work", quotas: [
        quota(.session, 72, resetsIn: 2.2, window: 5), quota(.weekly, 64, resetsIn: 60, window: 168),
        quota(.modelSpecific("fable"), 51, resetsIn: 60, window: 168),
    ], models: ["Opus 5.5", "Opus 5", "Haiku 5.5"])
    static let personal = AccountLimits(name: "Personal", quotas: [
        quota(.session, 100, resetsIn: 5, window: 5), quota(.weekly, 97, resetsIn: 129, window: 168),
    ], models: ["Sonnet 5.5", "Haiku 5.5"])

    static func line(_ model: String, tokens: Int, cost: Decimal = 0, requests: Int? = 0) -> ModelUsageLine {
        ModelUsageLine(model: model, totalTokens: tokens, cost: cost, requests: requests)
    }
}

@Suite
struct ModelNameTests {
    @Test(arguments: [
        ("claude-opus-5-5", "Opus 5.5"), ("claude-sonnet-5", "Sonnet 5"), ("claude-haiku-4-5-20251001", "Haiku 4.5"),
        ("claude-3-5-sonnet-20241022", "Sonnet 3.5"), ("claude-opus-5-5-fast", "Opus 5.5 fast"),
        ("gpt-6-luna", "gpt-6-luna"), ("qwen3-coder:30b", "qwen3-coder"), ("", ""), ("20250101", "20250101"),
    ])
    func `should name a model for people and leave what it doesn't know as written`(id: String, name: String) {
        #expect(ModelName.short(id) == name)
    }

    @Test func `should add up two ids of one model`() {
        let lines = ModelName.named([Sample.line("claude-opus-5-5", tokens: 3), Sample.line("claude-opus-5-5-20260110", tokens: 4)])
        #expect(lines.map(\.model) == ["Opus 5.5"])
        #expect(lines[0].spend.totalTokens == 7)
    }
}

@Suite
struct ModelAdviceTests {
    @Test func `should pick a model and account per kind of work and name the account to avoid`() {
        let advice = ModelAdvice([Sample.client, Sample.work, Sample.personal], at: Sample.now)

        #expect(advice.picks.map { "\($0.model) on \($0.account)" }
            == ["Fable 5.2 on Work", "Opus 5.5 on Work", "Haiku 5.5 on Personal"])
        #expect(advice.picks.map(\.quota.percentRemaining) == [51, 64, 97])
        #expect(advice.picks.map(\.quota.quotaType) == [.modelSpecific("fable"), .weekly, .weekly])
        #expect(advice.avoid.map(\.account) == ["Client"])
        #expect(advice.avoid[0].model == nil)
        #expect(advice.avoid[0].quota.quotaType == .weekly)
    }

    @Test func `should never name a model the account has not used and has no limit for`() {
        let advice = ModelAdvice([Sample.personal], at: Sample.now)

        #expect(advice.picks.map { "\($0.work.rawValue) \($0.model)" } == ["everyday Sonnet 5.5", "quick Haiku 5.5"])
    }

    @Test func `should prefer an account that lasts over one with more left that won't`() {
        let burning = AccountLimits(name: "Burning", quotas: [Sample.quota(.weekly, 80, resetsIn: 160, window: 168)], models: ["Opus 5.5"])
        let steady = AccountLimits(name: "Steady", quotas: [Sample.quota(.weekly, 40, resetsIn: 20, window: 168)], models: ["Opus 5.5"])

        #expect(ModelAdvice([burning, steady], at: Sample.now).picks.first?.account == "Steady")
    }

    @Test func `should say only what to avoid when every account is out, and nothing without limits`() {
        let out = ModelAdvice([Sample.client], at: Sample.now)
        #expect(out.picks.isEmpty)
        #expect(out.avoid.count == 1)
        #expect(ModelAdvice([AccountLimits(name: "Work", quotas: [], models: ["Opus 5.5"])], at: Sample.now).isEmpty)
        #expect(ModelAdvice([], at: Sample.now).isEmpty)
    }

    @Test func `should warn of one empty model on an account that is otherwise fine`() {
        let account = AccountLimits(name: "Work", quotas: [
            Sample.quota(.weekly, 64, resetsIn: 60, window: 168), Sample.quota(.modelSpecific("fable"), 0, resetsIn: 60, window: 168),
        ], models: ["Fable 5.2", "Opus 5.5"])

        let advice = ModelAdvice([account], at: Sample.now)

        #expect(advice.avoid.map(\.model) == ["Fable"])
        #expect(advice.picks.first { $0.work == .hard }?.model == "Opus 5.5")
    }

    @Test func `should ignore a limit whose reset has passed`() {
        let account = AccountLimits(name: "Work", quotas: [Sample.quota(.session, 0, resetsIn: -1, window: 5)], models: ["Opus 5.5"])
        #expect(ModelAdvice([account], at: Sample.now).isEmpty)
    }

    @Test func `should follow the person's own levels`() {
        #expect(ModelAdvice([Sample.work], levels: StatusLevels(warning: 80, critical: 70), at: Sample.now).picks.isEmpty)
    }
}

@Suite
struct LiveModelsTests {
    private func span(_ lines: [ModelUsageLine]) -> UsageSpan {
        UsageSpan(interval: DateInterval(start: Sample.now.addingTimeInterval(-300), duration: 300), lines: lines)
    }

    @Test func `should read each model's rate, share and accounts, busiest first, then the idle ones`() {
        let live = LiveModels([
            ("Work", span([Sample.line("claude-opus-5-5", tokens: 700, requests: 40), Sample.line("claude-haiku-5-5", tokens: 100, requests: 3)])),
            ("Client", span([Sample.line("claude-opus-5-5", tokens: 200, requests: 30)])),
        ], usedToday: ["Opus 5.5", "Fable 5.2"], limits: [Sample.client, Sample.work], at: Sample.now)

        #expect(live.rows.map(\.model) == ["Opus 5.5", "Haiku 5.5", "Fable 5.2"])
        #expect(live.rows[0].requestsPerMinute == 14)
        #expect(live.rows[0].tokensPerMinute == 180)
        #expect(live.rows[0].share == 0.9)
        #expect(live.rows[0].accounts == ["Work", "Client"])
        #expect(live.rows[2].isIdle)
        #expect(live.rows[2].emptyOn.map(\.account) == ["Client"])
    }

    @Test func `should hold no rows when nothing ran today, and no rate a log can't give`() {
        #expect(LiveModels([], usedToday: [], limits: [], at: Sample.now).rows.isEmpty)
        let unnamed = LiveModels([("Codex", span([Sample.line("", tokens: 50, requests: nil)]))], usedToday: [], limits: [], at: Sample.now)
        #expect(unnamed.rows.map(\.model) == [""])
        #expect(unnamed.rows[0].requestsPerMinute == nil)
    }
}

@Suite
struct ModelFactTests {
    private let range = [
        Sample.line("Opus 5.5", tokens: 1610, cost: 2395, requests: 11_400), Sample.line("Sonnet 5.5", tokens: 1070, cost: 726, requests: 12_100),
        Sample.line("Haiku 5.5", tokens: 471, cost: 80, requests: 7_960), Sample.line("Fable 5.2", tokens: 317, cost: 1574, requests: 1_675),
    ]

    @Test func `should compare the dearest model with the most used one and find the cheap worker`() {
        let facts = ModelFact.from(range, cacheSavings: 0, low: ("Client", [Sample.line("Opus 5.5", tokens: 61), Sample.line("Fable 5.2", tokens: 39)]))

        guard case .dearer(let model, let times, let other) = facts[0] else { Issue.record("no price fact"); return }
        #expect((model, other) == ("Fable 5.2", "Opus 5.5"))
        #expect(abs(times - 4.47) < 0.01)
        guard case .cheapWorker("Haiku 5.5", let requests, let cost) = facts[1] else { Issue.record("no worker fact"); return }
        #expect(abs(requests - 0.24) < 0.01)
        #expect(abs(cost - 0.017) < 0.01)
        #expect(facts[2] == .weighsOn(account: "Client", model: "Opus 5.5", share: 0.61))
    }

    @Test func `should say nothing on one model, a handful of calls or calls it doesn't know`() {
        #expect(ModelFact.from([range[0]], cacheSavings: 0, low: ("Client", [range[0]])).isEmpty)
        #expect(ModelFact.from([Sample.line("A", tokens: 9, cost: 1, requests: 3), Sample.line("B", tokens: 1, cost: 9, requests: 2)],
                               cacheSavings: 0, low: nil).isEmpty)
        #expect(ModelFact.from([Sample.line("A", tokens: 9, cost: 1, requests: nil), Sample.line("B", tokens: 1, cost: 9, requests: nil)],
                               cacheSavings: 0, low: nil).isEmpty)
        #expect(ModelFact.from([], cacheSavings: 0, low: nil).isEmpty)
    }

    @Test func `should say what the cache saved once it is a dollar`() {
        #expect(ModelFact.from([], cacheSavings: 12, low: nil) == [.cacheSaved(12)])
        #expect(ModelFact.from([], cacheSavings: 0.4, low: nil).isEmpty)
    }
}

@Suite
struct ModelTopTests {
    private let lines = (1...6).map { Sample.line("m\($0)", tokens: $0 * 100, requests: 1) }

    @Test func `should keep the four largest models and add up the rest as Other`() {
        let rest = ModelTop.rest(of: lines) { Double($0.totalTokens) }
        let folded = ModelTop.folded(lines, rest: rest)

        #expect(rest == ["m1", "m2"])
        #expect(Set(folded.map(\.model)) == ["m3", "m4", "m5", "m6", ModelTop.other])
        #expect(folded.first { $0.model == ModelTop.other }?.spend.totalTokens == 300)
        #expect(folded.reduce(0) { $0 + $1.spend.totalTokens } == 2100)
    }

    @Test func `should list the largest first and Other last, whatever its size`() {
        let listed = ModelTop.ranked([Sample.line(ModelTop.other, tokens: 900, requests: 1), Sample.line("b", tokens: 5, requests: 1),
                                      Sample.line("a", tokens: 5, requests: 1)] + lines) { Double($0.totalTokens) }
        #expect(listed.map(\.model) == ["m6", "m5", "m4", "m3", "m2", "m1", "a", "b", ModelTop.other])
    }

    @Test func `should have no Other for four models or five`() {
        let four = Array(lines.prefix(4))
        #expect(ModelTop.folded(four, rest: ModelTop.rest(of: four) { Double($0.totalTokens) }) == four)
        #expect(ModelTop.rest(of: Array(lines.prefix(5))) { Double($0.totalTokens) }.isEmpty)
    }

    @Test func `should add up the live models past the first four, idle ones included by name`() throws {
        let span = UsageSpan(interval: DateInterval(start: Sample.now, duration: 300), lines: lines)
        let live = LiveModels([("Work", span)], usedToday: ["m7"], limits: [], at: Sample.now)
        let top = live.top
        let other = try #require(top.other)

        #expect(top.rows.map(\.model) == ["m6", "m5", "m4", "m3"])
        #expect(other.models == ["m2", "m1", "m7"])
        #expect(other.row.accounts == ["Work"])
        #expect(other.row.tokensPerMinute == 60)
        #expect(abs(top.rows.reduce(other.row.share) { $0 + $1.share } - 1) < 0.0001)
    }
}
