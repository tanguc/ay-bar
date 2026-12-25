import DataSources
import Foundation
import Providers
import Quotas
import Testing

/// Codex's usage history as data: `codex.json`'s `usageHistory`, read from
/// the session logs Codex writes, one `token_count` line per turn.
@MainActor
@Suite
struct CodexUsageHistoryTests {
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func history() throws -> UsageHistory {
        let definition = try #require(try ProviderFactory.builtIn("codex").defaultAccountHistory)
        return UsageHistory(log: DataSources.makeUsageLog(definition, environment: { _ in nil }, homeDirectory: home))
    }

    private func report() async throws -> DailyUsageReport {
        let history = try history()
        await history.read()
        return try #require(history.report)
    }

    private func write(_ jsonl: String, to name: String = "rollout-2026-10-04T08-00-00-test.jsonl") throws {
        let dir = home.appendingPathComponent(".codex/sessions/2026/10/04")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try jsonl.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    private static func stamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static var yesterdayNoon: Date {
        let calendar = DataSources.calendar()
        return calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: Date()))!.addingTimeInterval(43_200)
    }

    /// A turn: `last` is this turn's usage, `total` the session's running sum.
    private static func turn(input: Int, cached: Int, output: Int, totalInput: Int, totalOutput: Int,
                             at: Date = Date()) -> String {
        let last = #"{"input_tokens":\#(input),"cached_input_tokens":\#(cached),"output_tokens":\#(output),"total_tokens":\#(input + output)}"#
        let total = #"{"input_tokens":\#(totalInput),"cached_input_tokens":\#(cached),"output_tokens":\#(totalOutput),"total_tokens":\#(totalInput + totalOutput)}"#
        return #"{"timestamp":"\#(stamp(at))","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":\#(total),"last_token_usage":\#(last)}}}"#
    }

    @Test func `should count each turn's tokens today, with cached input as cache reads`() async throws {
        try write([
            Self.turn(input: 1000, cached: 600, output: 50, totalInput: 1000, totalOutput: 50),
            Self.turn(input: 2000, cached: 1500, output: 80, totalInput: 3000, totalOutput: 130)
        ].joined(separator: "\n"))

        let today = try await report().today

        #expect(today.inputTokens == 900)        // (1000 − 600) + (2000 − 1500)
        #expect(today.cacheReadTokens == 2100)
        #expect(today.outputTokens == 130)
        #expect(today.totalTokens == 1030)
    }

    @Test func `should show the default login's usage from where Codex keeps it on this Mac`() async throws {
        try write(Self.turn(input: 1000, cached: 0, output: 50, totalInput: 1000, totalOutput: 50))
        let codexHome = home.appendingPathComponent(".codex").path
        let codex = try ProviderFactory.make("codex", settings: InMemoryProviderSettings(),
                                             environment: { $0 == "CODEX_HOME" ? codexHome : nil },
                                             keptUsage: home.appendingPathComponent("kept"))

        let history = try #require(codex.defaultAccount.usageHistory)
        await history.read()

        #expect(history.report?.today.totalTokens == 1050)
        #expect(FileManager.default.fileExists(atPath: home.appendingPathComponent("kept/codex.json").path))
    }

    @Test func `should count a turn once when Codex writes it twice`() async throws {
        let turn = Self.turn(input: 1000, cached: 0, output: 50, totalInput: 1000, totalOutput: 50)
        try write([turn, turn].joined(separator: "\n"))

        #expect(try await report().today.totalTokens == 1050)
    }

    @Test func `should count only the turns that carry usage`() async throws {
        try write([
            #"{"timestamp":"\#(Self.stamp())","type":"event_msg","payload":{"type":"token_count","info":null}}"#,
            #"{"timestamp":"\#(Self.stamp())","type":"turn_context","payload":{"model":"gpt-x"}}"#,
            Self.turn(input: 100, cached: 0, output: 10, totalInput: 100, totalOutput: 10)
        ].joined(separator: "\n"))

        #expect(try await report().today.totalTokens == 110)
    }

    @Test func `should count yesterday's turns as yesterday's`() async throws {
        try write([
            Self.turn(input: 100, cached: 0, output: 10, totalInput: 100, totalOutput: 10, at: Self.yesterdayNoon),
            Self.turn(input: 200, cached: 0, output: 20, totalInput: 300, totalOutput: 30)
        ].joined(separator: "\n"))

        let report = try await report()

        #expect(report.previous.totalTokens == 110)
        #expect(report.today.totalTokens == 220)
    }

    // MARK: - The provider a session's requests went to

    private static func session(_ provider: String?) -> String {
        let named = provider.map { #","model_provider":"\#($0)""# } ?? ""
        return #"{"timestamp":"\#(stamp())","type":"session_meta","payload":{"id":"s"\#(named)}}"#
    }

    private static func switched(to provider: String) -> String {
        #"{"timestamp":"\#(stamp())","type":"event_msg","payload":{"type":"thread_settings_applied","thread_settings":{"model_provider_id":"\#(provider)"}}}"#
    }

    @Test(arguments: [(nil, 1050), ("openai", 1050), ("acme-gateway", 0)] as [(String?, Int)])
    func `should count a session on OpenAI or one that names no provider, and leave out another provider's`(provider: String?, tokens: Int) async throws {
        try write([Self.session(provider), Self.turn(input: 1000, cached: 0, output: 50, totalInput: 1000, totalOutput: 50)].joined(separator: "\n"))
        let history = try history()
        await history.read()
        #expect((history.report?.today.totalTokens ?? 0) == tokens)
    }

    @Test func `should count only the turns on OpenAI when a session changes provider in the middle`() async throws {
        try write([
            Self.session("openai"),
            Self.turn(input: 100, cached: 0, output: 1, totalInput: 100, totalOutput: 1),
            Self.switched(to: "acme-gateway"),
            Self.turn(input: 2000, cached: 0, output: 2, totalInput: 2100, totalOutput: 3),
            Self.switched(to: "openai"),
            Self.turn(input: 400, cached: 0, output: 4, totalInput: 2500, totalOutput: 7),
        ].joined(separator: "\n"))

        #expect(try await report().today.totalTokens == 505)
    }

    @Test func `should show no cost for Codex's history, since its logs name no model`() throws {
        #expect(try !history().knowsCost)
    }

    @Test func `should read an added login's history from its own Codex folder`() throws {
        let definition = try ProviderFactory.builtIn("codex")
        let account = try #require(definition.usageHistory(forAccount: ["folder": "/tmp/work-codex"]))
        #expect(account.records.source == .files(glob: "/tmp/work-codex/sessions/**/rollout-*.jsonl", format: .jsonLines))
    }
}
