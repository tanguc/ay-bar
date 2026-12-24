// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Testing
import Foundation
import Domain
@testable import AyBar

/// *claude-mem*: its worker's usage and metrics read into one page, green,
/// amber or red by the thresholds, plus its part of the gateway's requests.
@Suite @MainActor
struct ClaudeMemTests {
    // MARK: - fixtures

    static let usage24h = """
    {"window":"24h","sinceEpochMs":1797328200000,"untilEpochMs":1797414600000,"bucket":"hour",
     "totals":{"requests":412,"errors":9,"inputTokens":5120000,"outputTokens":98000,"cacheReadTokens":4300000,
               "requestsWithoutUsage":9,"avgLatencyMs":6100,"errorsByOutcome":{"rate_limited":7,"unavailable":2}},
     "byModel":[{"key":"acme-large-2","requests":380,"errors":7,"inputTokens":4800000,"outputTokens":91000,
                 "cacheReadTokens":4100000,"requestsWithoutUsage":7,"avgLatencyMs":6000,"errorsByOutcome":{"rate_limited":7}},
                {"key":"acme-small-1","requests":32,"errors":2,"inputTokens":320000,"outputTokens":7000,
                 "cacheReadTokens":200000,"requestsWithoutUsage":2,"avgLatencyMs":null,"errorsByOutcome":{"unavailable":2}}],
     "byPurpose":[{"key":"observation","requests":400,"errors":9},{"key":"summary","requests":12,"errors":0}],
     "byEndpoint":[{"key":"primary","requests":400,"errors":9},{"key":"backup","requests":12,"errors":0}],
     "byProvider":[{"key":"openai-compatible","requests":412,"errors":9}],
     "series":[{"startEpochMs":1797328800000,"requests":17,"errors":0,"inputTokens":210000,"outputTokens":4100,"cacheReadTokens":180000}]}
    """

    static func usage1h(requests: Int = 10, errors: Int = 0, endpoints: String = #"{"key":"primary","requests":10}"#) -> String {
        """
        {"window":"1h","bucket":"5m",
         "totals":{"requests":\(requests),"errors":\(errors),"inputTokens":142865,"outputTokens":15980,"cacheReadTokens":76390,
                   "requestsWithoutUsage":0,"avgLatencyMs":9118,"errorsByOutcome":{}},
         "byModel":[],"byPurpose":[],"byEndpoint":[\(endpoints)],"byProvider":[],"series":[]}
        """
    }

    static func metrics(queued: Int = 105, oldest: String = "840", mode: String = "remote", connected: Bool = true,
                        keywordCount: Int = 0, searchP95: String = "420") -> String {
        """
        {"window":"1h","generatedAt":1797420000000,"uptimeSec":4180,
         "process":{"rssBytes":412000000,"heapUsedBytes":180000000,"cpuPercent":null},
         "queue":{"queued":\(queued),"held":64,"oldestQueuedAgeSec":\(oldest)},
         "chroma":{"mode":"\(mode)","connected":\(connected),"pendingRows":0,"consecutiveFailures":0,"lastErrorAt":null},
         "latency":{"search.semantic":{"count":12,"errors":0,"p50Ms":180,"p95Ms":\(searchP95),"maxMs":610},
                    "search.keyword_fallback":{"count":\(keywordCount),"errors":0,"p50Ms":null,"p95Ms":null,"maxMs":null},
                    "chroma.query":{"count":12,"errors":0,"p50Ms":150,"p95Ms":300,"maxMs":400},
                    "chroma.write":{"count":30,"errors":0,"p50Ms":90,"p95Ms":210,"maxMs":500},
                    "hook.ingest":{"count":60,"errors":0,"p50Ms":4,"p95Ms":12,"maxMs":40},
                    "llm.call":{"count":10,"errors":0,"p50Ms":8000,"p95Ms":14000,"maxMs":21000}},
         "series":[{"startEpochMs":1797416400000,"queued":null,"llmCalls":31,"llmErrors":0,"searchP95Ms":null}]}
        """
    }

    private func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }

    private func health(_ usage: String = usage1h(), metrics: String? = metrics()) throws -> ClaudeMemHealth {
        .assess(lastHour: try decode(ClaudeMemUsage.self, usage),
                metrics: try metrics.map { try decode(ClaudeMemMetrics.self, $0) })
    }

    // MARK: - reading the worker's answers

    @Test func `should read the totals, groups and error outcomes of a usage window`() throws {
        let usage = try decode(ClaudeMemUsage.self, Self.usage24h)
        #expect(usage.window == "24h")
        #expect(usage.totals.requests == 412)
        #expect(usage.totals.cacheReadTokens == 4_300_000)
        #expect(usage.totals.errorsByOutcome == ["rate_limited": 7, "unavailable": 2])
        #expect(usage.byModel.map(\.key) == ["acme-large-2", "acme-small-1"])
        #expect(usage.byModel[1].avgLatencyMs == nil)
        #expect(usage.byPurpose[1].inputTokens == 0)
        #expect(usage.fallbackEndpoints.map(\.key) == ["backup"])
    }

    @Test func `should read a metrics answer with its missing values left empty`() throws {
        let metrics = try decode(ClaudeMemMetrics.self, Self.metrics(oldest: "null", searchP95: "null"))
        #expect(metrics.uptimeSec == 4180)
        #expect(metrics.queue == .init(queued: 105, held: 64, oldestQueuedAgeSec: nil))
        #expect(metrics.chroma == .init(mode: "remote", connected: true, pendingRows: 0, consecutiveFailures: 0))
        #expect(metrics.latency(.semanticSearch)?.p95Ms == nil)
        #expect(metrics.latency(.llmCall)?.p95Ms == 14_000)
        #expect(Set(metrics.latency.keys) == Set(ClaudeMemMetrics.Operation.allCases.map(\.rawValue)))
    }

    // MARK: - status rules

    @Test func `should be fine when every number is under its threshold`() throws {
        let health = try health()
        #expect(health.level == .ok)
        #expect(health.reasons.isEmpty)
    }

    @Test func `should be fine without the metrics endpoint`() throws {
        #expect(try health(metrics: nil).level == .ok)
    }

    @Test func `should go red when Chroma is disconnected`() throws {
        let health = try health(metrics: Self.metrics(connected: false))
        #expect(health.level == .critical)
        #expect(health.reasons == [.chromaDisconnected])
    }

    @Test func `should stay fine when Chroma is turned off rather than disconnected`() throws {
        let metrics = Self.metrics(mode: "disabled", connected: false)
        #expect(try health(metrics: metrics).level == .ok)
        #expect(ClaudeMemWords.chroma(try decode(ClaudeMemMetrics.self, metrics).chroma) == "Disabled")
    }

    @Test func `should go red when more than a fifth of the last hour's model calls failed`() throws {
        #expect(try health(Self.usage1h(requests: 10, errors: 3)).reasons == [.highErrorRate(0.3)])
        #expect(try health(Self.usage1h(requests: 10, errors: 2)).level == .warning)
    }

    @Test func `should go amber when the queue is deep or old`() throws {
        #expect(try health(metrics: Self.metrics(queued: 201)).reasons == [.queueDeep(201)])
        #expect(try health(metrics: Self.metrics(queued: 200)).level == .ok)
        #expect(try health(metrics: Self.metrics(oldest: "1801")).reasons == [.queueOld(1801)])
    }

    @Test func `should go amber when keyword search stood in for semantic search`() throws {
        let health = try health(metrics: Self.metrics(keywordCount: 2))
        #expect(health.level == .warning)
        #expect(health.reasons == [.keywordFallback(2)])
    }

    @Test func `should go amber when a fallback endpoint served more than a tenth of the last hour`() throws {
        let mostlyPrimary = #"{"key":"primary","requests":91},{"key":"backup","requests":9}"#
        let manyFallbacks = #"{"key":"primary","requests":80},{"key":"backup","requests":20}"#
        #expect(try health(Self.usage1h(endpoints: mostlyPrimary)).level == .ok)
        #expect(try health(Self.usage1h(endpoints: manyFallbacks)).reasons == [.fallbackEndpoint(0.2)])
    }

    @Test func `should go amber when semantic search is slower than three seconds`() throws {
        #expect(try health(metrics: Self.metrics(searchP95: "3200")).reasons == [.slowSearch(3200)])
    }

    @Test func `should list the worst reason first and take its colour`() throws {
        let health = try health(Self.usage1h(requests: 10, errors: 5), metrics: Self.metrics(queued: 500))
        #expect(health.level == .critical)
        #expect(health.reasons == [.highErrorRate(0.5), .queueDeep(500)])
    }

    // MARK: - the worker's address

    @Test func `should find the worker where claude-mem's settings say`() {
        let settings = Data(#"{"CLAUDE_MEM_WORKER_HOST":"127.0.0.2","CLAUDE_MEM_WORKER_PORT":"40001","OTHER":"x"}"#.utf8)
        let worker = ClaudeMemWorker.reading(settings)
        #expect(worker == ClaudeMemWorker(host: "127.0.0.2", port: 40001))
        #expect(worker.url("/api/metrics", window: "1h")?.absoluteString == "http://127.0.0.2:40001/api/metrics?window=1h")
    }

    @Test func `should use claude-mem's default worker when its settings say nothing`() {
        #expect(ClaudeMemWorker.reading(nil) == .fallback)
        #expect(ClaudeMemWorker.reading(Data("{}".utf8)) == .fallback)
    }

    // MARK: - the watch

    /// A claude-mem folder as an install leaves it: with its settings file
    private func folder(settings: String? = "{}") throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "claude-mem-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let settings {
            try Data(settings.utf8).write(to: folder.appending(path: "settings.json"))
        }
        return folder
    }

    /// Every request a worker was asked
    private actor Asked {
        private(set) var urls: [URL] = []
        func add(_ url: URL) { urls.append(url) }
    }

    private static func counting(_ asked: Asked, answers: [String: String] = [:]) -> ClaudeMemWatch.Fetch {
        let inner = worker(answers)
        return { url in
            await asked.add(url)
            return try await inner(url)
        }
    }

    /// The switch in Settings, as the watch reads it
    @MainActor private final class Switch {
        var on = true
    }

    /// A worker that answers each path and window from a table, 404 otherwise
    private static func worker(_ answers: [String: String]) -> ClaudeMemWatch.Fetch {
        { url in
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let window = components?.queryItems?.first { $0.name == "window" }?.value ?? ""
            guard let body = answers["\(url.path)?\(window)"] else { return (Data("not found".utf8), 404) }
            return (Data(body.utf8), 200)
        }
    }

    @Test func `should show nothing when claude-mem is not installed`() async {
        let missing = FileManager.default.temporaryDirectory.appending(path: "no-claude-mem-\(UUID().uuidString)")
        let watch = ClaudeMemWatch(folder: missing, fetch: Self.worker([:]), ledger: nil)
        await watch.refresh()
        #expect(watch.state == .absent)
    }

    @Test func `should go red when the worker does not answer`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let watch = ClaudeMemWatch(folder: home, fetch: { _ in throw URLError(.cannotConnectToHost) }, ledger: nil)
        await watch.refresh(now: now)
        #expect(watch.state == .unreachable(since: now))
        #expect(watch.state.health?.level == .critical)

        await watch.refresh(now: now.addingTimeInterval(60))
        #expect(watch.state == .unreachable(since: now))
    }

    @Test func `should read usage and leave metrics out while the worker has no metrics endpoint`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker([
            "/api/llm-usage?1h": Self.usage1h(),
            "/api/llm-usage?24h": Self.usage24h,
        ]), ledger: nil)
        await watch.refresh()
        guard case let .answering(reading) = watch.state else {
            Issue.record("expected an answering worker, got \(watch.state)")
            return
        }
        #expect(reading.lastHour.totals.requests == 10)
        #expect(reading.lastDay?.totals.requests == 412)
        #expect(reading.metrics == nil)
        #expect(reading.health.level == .ok)
    }

    @Test func `should read metrics when the worker has them`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker([
            "/api/llm-usage?1h": Self.usage1h(),
            "/api/metrics?1h": Self.metrics(queued: 250),
        ]), ledger: nil)
        await watch.refresh()
        #expect(watch.state.health?.reasons == [.queueDeep(250)])
    }

    @Test func `should read at once when asked, and tell when the worker last answered`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]), ledger: nil)
        #expect(watch.lastRead == nil)
        await watch.readNow()
        #expect(watch.lastRead != nil)
        #expect(!watch.isReading)
    }

    @Test func `should never poll faster than once a minute`() {
        #expect(ClaudeMemWatch.minimumInterval == .seconds(60))
    }

    // MARK: - found, and switched on

    @Test func `should not call claude-mem installed for a folder without its settings file`() throws {
        let bare = try folder(settings: nil)
        let installed = try folder()
        defer {
            try? FileManager.default.removeItem(at: bare)
            try? FileManager.default.removeItem(at: installed)
        }
        #expect(!ClaudeMemWorker.isInstalled(in: bare))
        #expect(ClaudeMemWorker.isInstalled(in: installed))
    }

    @Test func `should show nothing and ask nothing when claude-mem's folder has no settings file`() async throws {
        let home = try folder(settings: nil)
        defer { try? FileManager.default.removeItem(at: home) }
        let asked = Asked()
        let watch = ClaudeMemWatch(folder: home, fetch: Self.counting(asked), ledger: nil)
        await watch.refresh()
        #expect(watch.state == .absent)
        #expect(!watch.installed)
        #expect(await asked.urls.isEmpty)
    }

    @Test func `should ask nothing of the worker while the switch is off`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let asked = Asked()
        let flag = Switch()
        flag.on = false
        let watch = ClaudeMemWatch(folder: home, fetch: Self.counting(asked), ledger: nil, enabled: { flag.on })
        await watch.refresh()
        await watch.refresh()
        #expect(watch.state == .absent)
        #expect(watch.installed)
        #expect(await asked.urls.isEmpty)
    }

    @Test func `should show it again when the switch comes back on`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let flag = Switch()
        flag.on = false
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]),
                                   ledger: nil, enabled: { flag.on })
        await watch.refresh()
        #expect(watch.state == .absent)

        flag.on = true
        await watch.refresh()
        #expect(watch.state.health?.level == .ok)
    }

    @Test func `should hide it when the switch goes off while the worker answers`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let flag = Switch()
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]),
                                   ledger: nil, enabled: { flag.on })
        await watch.refresh()
        #expect(watch.state != .absent)

        flag.on = false
        await watch.refresh()
        #expect(watch.state == .absent)
    }

    @Test func `should hide it again when claude-mem's settings file goes away`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]), ledger: nil)
        await watch.refresh()
        #expect(watch.installed)

        try FileManager.default.removeItem(at: home.appending(path: "settings.json"))
        await watch.refresh()
        #expect(watch.state == .absent)
        #expect(!watch.installed)
    }

    @Test func `should look again every ten minutes while nothing shows and every minute once it does`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let flag = Switch()
        flag.on = false
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]),
                                   ledger: nil, enabled: { flag.on })
        await watch.refresh()
        #expect(watch.pause == .seconds(600))

        flag.on = true
        await watch.refresh()
        #expect(watch.pause == ClaudeMemWatch.minimumInterval)
    }

    @Test func `should read the worker at once when the poll restarts`() async throws {
        let home = try folder()
        defer { try? FileManager.default.removeItem(at: home) }
        let watch = ClaudeMemWatch(folder: home, fetch: Self.worker(["/api/llm-usage?1h": Self.usage1h()]), ledger: nil)
        #expect(watch.state == .absent)

        watch.recheck()
        defer { watch.stop() }
        for _ in 0..<100 where watch.state == .absent {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(watch.state.health?.level == .ok)
    }

    // MARK: - the gateway ledger

    private func ledgerLine(id: String, client: String?, at: Date = Date()) -> String {
        let time = ISO8601DateFormatter().string(from: at)
        let clientField = client.map { #","client":"\#($0)""# } ?? ""
        return #"{"v":1,"id":"\#(id)","at":"\#(time)","provider":"acme","model":"acme-large-2","failed":false,"latency_ms":120.5,"tokens":{"input":10,"output":2,"reasoning":0,"cache_read":0,"cache_write":0}\#(clientField)}"#
    }

    private func ledger(_ lines: [String]) throws -> (GatewayLedger, URL) {
        let home = try folder()
        let file = home.appending(path: "usage/usage-today.jsonl")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file)
        return (GatewayLedger(folder: "~/usage", homeDirectory: home, environment: { _ in nil }), home)
    }

    @Test func `should count claude-mem's part of today's gateway requests once per request`() async throws {
        let (ledger, home) = try ledger([
            ledgerLine(id: "a", client: "claude-mem"),
            ledgerLine(id: "a", client: "claude-mem"),
            ledgerLine(id: "b", client: "claude-mem"),
            ledgerLine(id: "c", client: "shared"),
            ledgerLine(id: "d", client: nil),
        ])
        defer { try? FileManager.default.removeItem(at: home) }
        let share = await ledger.shareToday()
        #expect(share == GatewayClientShare(claudeMem: 2, all: 4))
        #expect(share.map { ClaudeMemWords.percent($0.fraction) } == "50%")
    }

    @Test func `should say nothing of the gateway share before the ledger names clients`() async throws {
        let (ledger, home) = try ledger([ledgerLine(id: "a", client: nil), ledgerLine(id: "b", client: nil)])
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(await ledger.shareToday() == nil)
    }

    // MARK: - words

    @Test func `should print counts, latencies and ages short`() throws {
        #expect(ClaudeMemWords.tokens(5_120_000) == "5.1M")
        #expect(ClaudeMemWords.tokens(98_000) == "98K")
        #expect(ClaudeMemWords.tokens(500) == "500")
        #expect(ClaudeMemWords.latency(420) == "420 ms")
        #expect(ClaudeMemWords.latency(6_100) == "6.1 s")
        #expect(ClaudeMemWords.age(4_180) == "1h 9m")
        #expect(ClaudeMemWords.age(840) == "14m")
        #expect(ClaudeMemWords.percent(0.004) == "<1%")
        let usage = try decode(ClaudeMemUsage.self, Self.usage24h)
        #expect(ClaudeMemWords.errorBreakdown(usage.totals) == "Rate limited 7, unavailable 2")
        #expect(ClaudeMemWords.purposes(usage.byPurpose) == "Observation 97%, summary 3%")
        #expect(ClaudeMemWords.mostlyServedBy(usage) == "By backup")
        #expect(usage.fallbackRequests == 12)
        let metrics = try decode(ClaudeMemMetrics.self, Self.metrics())
        #expect(ClaudeMemWords.queue(metrics.queue) == "105 queued, oldest 14m")
        #expect(ClaudeMemWords.chroma(metrics.chroma) == "Remote, connected, 0 pending")
        #expect(ClaudeMemWords.otherP95(metrics) == "Search 420 ms, Chroma write 210 ms, ingest 12 ms")
        #expect(ClaudeMemWords.otherP95(ClaudeMemMetrics()) == nil)
    }

    @Test(arguments: [(0, "0%"), (0.0004, "<0.1%"), (0.004, "0.4%"), (0.017, "1.7%"), (0.0996, "10%"), (0.19, "19%")])
    func `should print an error rate to a tenth while that says something`(rate: Double, text: String) {
        #expect(ClaudeMemWords.rate(rate) == text)
    }

    @Test func `should go amber above a tenth of failed model calls, before red`() throws {
        #expect(try health(Self.usage1h(requests: 100, errors: 10)).level == .ok)
        #expect(try health(Self.usage1h(requests: 100, errors: 19)).reasons == [.highErrorRate(0.19)])
        #expect(try health(Self.usage1h(requests: 100, errors: 19)).level == .warning)
        #expect(try health(Self.usage1h(requests: 100, errors: 21)).level == .critical)
        #expect(ClaudeMemWords.level(.unreachable) == "Not answering")
        #expect(ClaudeMemWords.unreachable(since: .now).hasPrefix("Since "))
    }
}
