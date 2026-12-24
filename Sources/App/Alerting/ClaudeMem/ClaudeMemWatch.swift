// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Observation
import Diagnostics
import Domain

/// fork: where claude-mem's worker listens, read from claude-mem's own
/// settings file. Only the host and the port are read from it, nothing else
struct ClaudeMemWorker: Equatable {
    var host: String
    var port: Int

    static let fallback = ClaudeMemWorker(host: "127.0.0.1", port: 37777)

    static var defaultFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude-mem")
    }

    /// Whether claude-mem is installed here: its settings file, the one the
    /// worker's address is read from, exists. A stat of one file, no network
    static func isInstalled(in folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: "settings.json").path)
    }

    /// The worker the settings name, the default one for what they leave out
    static func reading(_ settings: Data?) -> ClaudeMemWorker {
        guard let settings,
              let json = try? JSONSerialization.jsonObject(with: settings) as? [String: Any] else { return fallback }
        let host = (json["CLAUDE_MEM_WORKER_HOST"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallback.host
        let port = (json["CLAUDE_MEM_WORKER_PORT"] as? String).flatMap(Int.init)
            ?? (json["CLAUDE_MEM_WORKER_PORT"] as? Int) ?? fallback.port
        return ClaudeMemWorker(host: host, port: port)
    }

    func url(_ path: String, window: String) -> URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port
        components.path = path
        components.queryItems = [URLQueryItem(name: "window", value: window)]
        return components.url
    }
}

/// fork: what the claude-mem page shows
enum ClaudeMemState: Equatable {
    /// claude-mem is not installed on this Mac, or its switch is off: no Apps tab
    case absent
    /// the worker did not answer its usage endpoint
    case unreachable(since: Date)
    case answering(ClaudeMemReading)

    var health: ClaudeMemHealth? {
        switch self {
        case .absent: nil
        case .unreachable: .unreachable
        case .answering(let reading): reading.health
        }
    }
}

/// fork: one round of the worker's answers
struct ClaudeMemReading: Equatable {
    var lastHour: ClaudeMemUsage
    var lastDay: ClaudeMemUsage?
    /// `nil` while the worker has no metrics endpoint, or it failed
    var metrics: ClaudeMemMetrics?
    var gatewayShare: GatewayClientShare?
    var health: ClaudeMemHealth

    init(lastHour: ClaudeMemUsage, lastDay: ClaudeMemUsage?, metrics: ClaudeMemMetrics?,
         gatewayShare: GatewayClientShare?) {
        self.lastHour = lastHour
        self.lastDay = lastDay
        self.metrics = metrics
        self.gatewayShare = gatewayShare
        self.health = .assess(lastHour: lastHour, metrics: metrics)
    }
}

/// fork: the gateway's usage ledger, counted for claude-mem's share of
/// today's requests. Read through the same `UsageLog` the providers' usage
/// history uses, so a replayed line counts once; each log keeps what it read,
/// so a later round reads only what the gateway appended
struct GatewayLedger: Sendable {
    private let all: UsageLog
    private let claudeMem: UsageLog

    static let defaultFolder = "${LLM_ARCHIVE_USAGE:-~/.local/share/llm-archive/usage}"

    init(folder: String = GatewayLedger.defaultFolder,
         homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
         environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
         now: @escaping @Sendable () -> Date = { Date() }) {
        func log(where condition: Match?) -> UsageLog {
            // without a session gap every record is a session, so a day's
            // session count is its request count
            let records = UsageLog.Records(files: "\(folder)/*.jsonl", where: condition, at: "$.at", id: ["$.id"],
                                           tokens: UsageLog.Tokens(input: "$.tokens.input", output: "$.tokens.output"))
            return DataSources.makeUsageLog(UsageLog.Definition(records: records), environment: environment,
                                            homeDirectory: homeDirectory, now: now)
        }
        all = log(where: nil)
        claudeMem = log(where: Match(path: "$.client", equals: .string("claude-mem")))
    }

    /// claude-mem's part of today's requests, `nil` when no line names it
    func shareToday() async -> GatewayClientShare? {
        async let mine = claudeMem.days(last: 1).last?.sessionCount ?? 0
        async let every = all.days(last: 1).last?.sessionCount ?? 0
        return GatewayClientShare.of(claudeMem: await mine, all: await every)
    }
}

/// fork: reads claude-mem's worker and the gateway ledger every minute. Only
/// local reads: no keychain, no credential. Without claude-mem's settings file
/// or with its Settings switch off it reads nothing from the worker, and
/// looks for the file again only every ten minutes
@MainActor
@Observable
final class ClaudeMemWatch {
    /// Only assigned when it changes, so an unchanged round never repaints
    private(set) var state: ClaudeMemState = .absent

    /// Whether claude-mem's settings file was there at the last look, the
    /// switch aside. Settings words its row by it
    private(set) var installed = false

    /// When the worker last answered
    private(set) var lastRead: Date?

    /// Somebody asked for new numbers, and they are on their way
    private(set) var isReading = false

    /// The worker's answer: its body and HTTP status
    typealias Fetch = @Sendable (URL) async throws -> (Data, Int)

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private let ledger: GatewayLedger?
    @ObservationIgnored private let interval: Duration
    @ObservationIgnored private let enabled: @MainActor () -> Bool
    @ObservationIgnored private var poll: Task<Void, Never>?

    /// Never more often than this: claude-mem's worker is busy enough
    static let minimumInterval: Duration = .seconds(60)

    /// How often to look again while there is nothing to read, whether
    /// claude-mem is not installed or its switch is off
    static let absentInterval: Duration = .seconds(600)

    init(folder: URL = ClaudeMemWatch.defaultFolder, fetch: @escaping Fetch = ClaudeMemWatch.urlSession,
         ledger: GatewayLedger? = GatewayLedger(), interval: Duration = minimumInterval,
         enabled: @escaping @MainActor () -> Bool = { true }) {
        self.folder = folder
        self.fetch = fetch
        self.ledger = ledger
        self.interval = max(interval, Self.minimumInterval)
        self.enabled = enabled
    }

    /// How long the loop waits after a round
    var pause: Duration { state == .absent ? Self.absentInterval : interval }

    static var defaultFolder: URL { ClaudeMemWorker.defaultFolder }

    static let urlSession: Fetch = { url in
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.4)
        request.httpMethod = "GET"
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    func start() {
        guard poll == nil else { return }
        poll = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: self.pause)
            }
        }
    }

    /// Starts over with a round right now. For the switch changing
    func restart() {
        stop()
        start()
    }

    /// For Settings opening: looks again at once when nothing is shown, and
    /// leaves a running poll alone
    func recheck() {
        if state == .absent { restart() }
    }

    /// For the refresh button
    func readNow() async {
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }
        await refresh()
    }

    func stop() {
        poll?.cancel()
        poll = nil
    }

    func refresh(now: Date = .now) async {
        let found = ClaudeMemWorker.isInstalled(in: folder)
        if found != installed { installed = found }
        guard found, enabled() else {
            assign(.absent)
            return
        }
        let worker = ClaudeMemWorker.reading(try? Data(contentsOf: folder.appending(path: "settings.json")))
        let usage: ClaudeMemUsage? = await read(worker.url("/api/llm-usage", window: "1h"))
        // a round cancelled by the switch must not report the cancelled request as a dead worker
        guard !Task.isCancelled else { return }
        guard let lastHour = usage else {
            if case .unreachable = state { return }
            AppLog.monitor.info("claude-mem worker unreachable")
            assign(.unreachable(since: now))
            return
        }
        async let lastDay: ClaudeMemUsage? = read(worker.url("/api/llm-usage", window: "24h"))
        async let metrics: ClaudeMemMetrics? = read(worker.url("/api/metrics", window: "1h"))
        async let share = ledger?.shareToday()
        let reading = ClaudeMemReading(lastHour: lastHour, lastDay: await lastDay, metrics: await metrics,
                                       gatewayShare: await share)
        guard !Task.isCancelled else { return }
        if reading.health.level != state.health?.level {
            AppLog.monitor.info("claude-mem health: \(String(describing: reading.health.level))")
        }
        lastRead = now
        assign(.answering(reading))
    }

    private func assign(_ next: ClaudeMemState) {
        guard next != state else { return }
        state = next
    }

    /// The endpoint's answer decoded, `nil` for no answer, an error status
    /// (a 404 is a worker without that endpoint yet) or a body it cannot read
    private func read<T: Decodable>(_ url: URL?) async -> T? {
        guard let url, let (data, status) = try? await fetch(url), (200..<300).contains(status) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
