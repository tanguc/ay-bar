import Crypto
import Diagnostics
import Foundation
import Quotas

/// HOW TO EXTRACT A LOGIN'S USAGE HISTORY — the one part that differs per
/// provider. Built from a definition's `usageHistory` block, filled with the
/// login's values: where its tool's logs are and how a record reads.
/// `days(in:)` reads them into one stat per day
/// (docs/features/usage-history/daily-usage/design.md).
///
/// Every reader yields the same record, so deduplication, days and sessions
/// never learn which tool wrote the log. ay-bar has no prices of its own: a
/// log costs what it wrote down, and what went through ay-gateway costs what
/// the gateway says (`gateway`).
public struct UsageLog: Sendable {
    let definition: Definition
    let reader: LogReader
    /// The local calendar its days are counted in.
    public let calendar: Calendar
    let now: @Sendable () -> Date
    /// Changes whenever how the logs read does — the definition,
    /// where the files are — so days kept under an older one are
    /// summed again.
    public let fingerprint: String

    /// The start of the day that holds now.
    public var today: Date { calendar.startOfDay(for: now()) }

    /// Now, as this log's clock tells it.
    public var currentTime: Date { now() }

    /// Whether these logs can say what a day cost: a cost every
    /// shape of the log writes itself. Without one every cost reads zero.
    public var knowsCost: Bool { definition.records.shapes.allSatisfy { $0.cost != nil } }

    /// One stat per day of `range`, every date present; a day with nothing
    /// is an empty day. Unreadable files are skipped; a command that fails,
    /// or answers something its shapes cannot read, is an empty read.
    ///
    /// The reader is told from when to read and answers every record it has;
    /// `range` is cut here, never by the log.
    public func days(in range: DateRange) async -> [DailyUsageStat] {
        let raw = await reader.records(since: range.first)
        if let scan = await reader.scan {
            AppLog.probes.debug("Usage history: scanned the log's recent files (\(scan.reused) unchanged, \(scan.extended) appended, \(scan.reparsed) read in full)")
        }
        let records = LogRecord.deduplicated(raw)
        AppLog.probes.debug("Usage history: \(raw.count) raw records, \(records.count) after dedup")

        return DayAggregator.days(records, in: range, calendar: calendar, sessionGap: definition.sessionGap,
                                  countsRequests: countsRequests)
    }

    /// Whether a record is one model call. A log with one document a session
    /// can't say how many calls it took.
    public var countsRequests: Bool {
        if case .files(_, .json) = definition.records.source { return false }
        return true
    }

    /// What each of `intervals` spent, split by model. Read from the log each
    /// time: hours and minutes are asked for by a click, and never kept.
    public func spans(in intervals: [DateInterval]) async -> [UsageSpan] {
        guard let first = intervals.map(\.start).min() else { return [] }
        let records = LogRecord.deduplicated(await reader.records(since: first))
        return spans(of: records, in: intervals)
    }

    func spans(of records: [LogRecord], in intervals: [DateInterval]) -> [UsageSpan] {
        DayAggregator.spans(records, in: intervals, countsRequests: countsRequests)
    }

    /// Follows the log's end, for what was used in the last minutes. `nil` for
    /// a log that isn't appended to line by line: asking a command or a
    /// database every few seconds would cost more than the answer is worth.
    public func follower() -> UsageFollower? {
        guard case .jsonLines(let lines) = reader else { return nil }
        return UsageFollower(log: self, reader: lines.another())
    }

    /// The `count` days ending today.
    public func days(last count: Int) async -> [DailyUsageStat] {
        await days(in: .last(count, endingOn: now(), calendar: calendar))
    }
}

extension UsageLog {
    /// A definition's `usageHistory` block: the JSON, no behaviour.
    public struct Definition: Sendable, Equatable, Codable {
        public let records: Records
        /// A pause longer than this many seconds starts a working session;
        /// without one, each record is a session and no working time is known.
        public let sessionGap: Double?
        /// Other apps on this Mac that use the same plan and keep their own
        /// count — each read on its own, never added to these records. An
        /// added login's patch sets it to `null`: the apps belong to the Mac.
        public let otherApps: [OtherApp]?
        /// The other gateways a login names, beside the one of `records`.
        /// They are the login's own, so no definition has any.
        public var otherGateways: [OtherGateway] = []

        private enum CodingKeys: String, CodingKey { case records, sessionGap, otherApps }

        public init(records: Records, sessionGap: Double? = nil, otherApps: [OtherApp]? = nil) {
            self.records = records
            self.sessionGap = sessionGap
            self.otherApps = otherApps
        }
    }

    /// Another app's usage — `{label, records}`, read like a login's
    /// own logs and shown under its own name.
    public struct OtherApp: Sendable, Equatable, Codable {
        public let label: String
        public let records: Records

        public init(label: String, records: Records) {
            self.label = label
            self.records = records
        }

        /// How its days are read: its own records, nothing of the login's.
        public var definition: Definition { Definition(records: records) }
    }

    /// Another gateway that counts a login, with the key file for it.
    public struct OtherGateway: Sendable, Equatable {
        public let address: String
        public let keyFile: String
        public let account: GatewayAccount

        public init(address: String, keyFile: String, account: GatewayAccount) {
            self.address = address
            self.keyFile = keyFile
            self.account = account
        }
    }

    /// The log: where its records are — files on this Mac, or the answer of
    /// one fixed command or database query — and the shape a usage record is
    /// written in, or its `shapes`, when the log writes one more than one
    /// way. Paths are in the mapping's path language.
    public struct Records: Sendable, Equatable, Codable {
        /// Where the records are. The four cases are the whole of it, so a
        /// log that holds more than one, or none, cannot be written at all.
        public let source: Source
        /// The ways the log writes a record, in order: a line is read by the
        /// first whose `where` holds, and by it alone. One, unless the
        /// definition lists `shapes`.
        public let shapes: [Shape]
        /// Only the records of this provider, in a `jsonLines` log that says
        /// on lines of its own which one the records after them went to.
        public let provider: Provider?

        /// Which provider's records count. A line that has one of `named`
        /// holds for every record after it, up to the next such line. Records
        /// before the first one count, as in a log that never names any.
        public struct Provider: Sendable, Equatable, Codable {
            public let named: [String]
            public let `is`: String

            public init(named: [String], is name: String) {
                self.named = named
                self.is = name
            }
        }

        /// What a log is read from. A `command`'s answer needs no `format`: it
        /// is one JSON array whatever it holds, and how it is laid out is the
        /// reader's business.
        public enum Source: Sendable, Equatable {
            /// A glob: `**` any depth, `*` within one name; `~` and `${VAR:-default}` expand.
            case files(glob: String, format: Format)
            /// One fixed, read-only command whose JSON answer holds the records —
            /// a tool whose logs are a database it can query itself.
            case command(CommandCall)
            /// One fixed, read-only call on an app's own database, each row
            /// of the answer a record — the app's records without its CLI in
            /// between, so a subcommand's coming and going changes nothing.
            case sqlite(SQLiteCall)
            /// Requests ay-gateway counted. No log on this Mac is read: the
            /// gateway is asked for its totals.
            case gateway(GatewayAccount)
        }

        /// Records the gateway counts, which have no shape to read.
        public init(gateway: GatewayAccount) {
            self.init(source: .gateway(gateway), shapes: [])
        }

        /// A log that writes a record one way, its fields given inline.
        public init(files: String, format: Format = .jsonLines, where condition: Match? = nil, at: At,
                    id: [String] = [], model: String? = nil, project: String? = nil, tokens: Tokens = Tokens(), cost: String? = nil) {
            self.init(source: .files(glob: files, format: format),
                      shapes: [Shape(where: condition, at: at, id: id, model: model, project: project, tokens: tokens, cost: cost)])
        }

        /// A log that writes a record more than one way.
        public init(files: String, format: Format = .jsonLines, shapes: [Shape], provider: Provider? = nil) {
            self.init(source: .files(glob: files, format: format), shapes: shapes, provider: provider)
        }

        /// A log a fixed command answers: each element of its JSON array one
        /// record. Its `at` is a field of the row; a path names no file.
        public init(command: CommandCall, shapes: [Shape]) {
            self.init(source: .command(command), shapes: shapes)
        }

        /// A log an app's own database answers: each row one record. Its
        /// `at` is a field of the row.
        public init(sqlite: SQLiteCall, shapes: [Shape]) {
            self.init(source: .sqlite(sqlite), shapes: shapes)
        }

        init(source: Source, shapes: [Shape], provider: Provider? = nil) {
            self.source = source
            self.shapes = shapes
            self.provider = provider
        }

        /// A record's fields sit inline or in `shapes`, never both; in a list
        /// every shape has a `where`, so none silently takes another's lines;
        /// the log itself is files, a command or a database call — one of them.
        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let source = try Source(from: container)
            if case .gateway = source {
                self.init(source: source, shapes: [])
                return
            }
            let provider = try container.decodeIfPresent(Provider.self, forKey: .provider)
            if provider != nil {
                guard case .files(_, .jsonLines) = source else {
                    throw DecodingError.dataCorruptedError(forKey: .provider, in: container,
                        debugDescription: "Only a `jsonLines` log has lines that name the provider of the ones after them.")
                }
            }
            guard container.contains(.shapes) else {
                self.init(source: source, shapes: [try Shape(from: decoder)], provider: provider)
                return
            }
            if let inline = [CodingKeys.where, .at, .id, .model, .project, .tokens, .cost].first(where: container.contains) {
                throw DecodingError.dataCorruptedError(forKey: inline, in: container,
                    debugDescription: "A log gives its record's fields inline or in `shapes`, never both.")
            }
            let shapes = try container.decode([Shape].self, forKey: .shapes)
            guard !shapes.isEmpty, shapes.allSatisfy({ $0.where != nil }) else {
                throw DecodingError.dataCorruptedError(forKey: .shapes, in: container,
                    debugDescription: "`shapes` lists at least one shape, and every shape has a `where`.")
            }
            self.init(source: source, shapes: shapes, provider: provider)
        }

        /// A log read from files is written as before, so its fingerprint —
        /// and the days kept under it — stay put; a command's answer is named
        /// by its command, a database's by its call.
        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch source {
            case .gateway(let account): return try container.encode(account, forKey: .gateway)
            case .command(let call): try container.encode(call, forKey: .command)
            case .sqlite(let call): try container.encode(call, forKey: .sqlite)
            case .files(let glob, let format):
                try container.encode(glob, forKey: .files)
                try container.encode(format, forKey: .format)
            }
            try container.encodeIfPresent(provider, forKey: .provider)
            if shapes.count == 1 {
                try shapes[0].encode(to: encoder)
            } else {
                try container.encode(shapes, forKey: .shapes)
            }
        }

        enum CodingKeys: String, CodingKey { case files, command, sqlite, gateway, format, provider, shapes, `where`, at, id, model, project, tokens, cost }
    }

    /// A login as ay-gateway knows it, by its account there or by the host
    /// its key's requests go to.
    public enum GatewayAccount: Sendable, Equatable, Codable {
        /// The SHA-256 of the account's id on the gateway
        case account(String)
        case upstreamHost(String)

        private enum CodingKeys: String, CodingKey { case account, upstreamHost }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch (try container.decodeIfPresent(String.self, forKey: .account), try container.decodeIfPresent(String.self, forKey: .upstreamHost)) {
            case (let account?, nil): self = .account(account)
            case (nil, let host?): self = .upstreamHost(host)
            default:
                throw DecodingError.dataCorruptedError(forKey: .account, in: container,
                    debugDescription: "`gateway` names an `account` or an `upstreamHost`, one of them.")
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .account(let ref): try container.encode(ref, forKey: .account)
            case .upstreamHost(let host): try container.encode(host, forKey: .upstreamHost)
            }
        }
    }

    /// One way a log writes a usage record, read whole: its own filter and
    /// paths, never another shape's.
    public struct Shape: Sendable, Equatable, Codable {
        /// Only the records where this holds; its text is also a byte prefilter.
        public let `where`: Match?
        /// When — a field (ISO 8601 text or epoch seconds), or the file's path.
        public let at: At
        /// Together, a record's identity: written twice, it counts once — the last wins.
        public let id: [String]
        public let model: String?
        /// The field holding the working directory the record was spent in —
        /// the one word that attributes usage to a project. Read like the
        /// model; named at aggregation, never kept as a path.
        public let project: String?
        public let tokens: Tokens
        /// The log's own cost
        public let cost: String?

        public init(where condition: Match? = nil, at: At, id: [String] = [], model: String? = nil,
                    project: String? = nil, tokens: Tokens = Tokens(), cost: String? = nil) {
            self.where = condition
            self.at = at
            self.id = id
            self.model = model
            self.project = project
            self.tokens = tokens
            self.cost = cost
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(
                where: try container.decodeIfPresent(Match.self, forKey: .where),
                at: try container.decode(At.self, forKey: .at),
                id: try container.decodeIfPresent([String].self, forKey: .id) ?? [],
                model: try container.decodeIfPresent(String.self, forKey: .model),
                project: try container.decodeIfPresent(String.self, forKey: .project),
                tokens: try container.decodeIfPresent(Tokens.self, forKey: .tokens) ?? Tokens(),
                cost: try container.decodeIfPresent(String.self, forKey: .cost)
            )
        }

        private enum CodingKeys: String, CodingKey { case `where`, at, id, model, project, tokens, cost }
    }

    /// How a log is laid out — a closed list, one reader per case.
    public enum Format: String, Sendable, Equatable, Codable {
        /// One JSON object per line, appended to; read incrementally.
        case jsonLines
        /// One JSON document per file, one record.
        case json
    }

    /// When a record happened: a field of it, or — for a tool that names
    /// its files by time — the file's path.
    public enum At: Sendable, Equatable, Codable, ExpressibleByStringLiteral {
        /// A path to ISO 8601 text or epoch seconds.
        case field(String)
        case fromPath(FromPath)
        /// A field written in a format of its own, such as a bare day.
        case formatted(Formatted)

        /// A field's text read with `format` in `timeZone` — the user's own
        /// zone unless it says otherwise, so `2026-05-28` is that local day.
        /// Text the format doesn't give back exactly (`2026-02-30`) has no time.
        public struct Formatted: Sendable, Equatable, Codable {
            public let field: String
            public let format: String
            public let timeZone: String?

            public init(field: String, format: String, timeZone: String? = nil) {
                self.field = field
                self.format = format
                self.timeZone = timeZone
            }
        }

        /// The time in a file's path: the first capture of `pattern`, read
        /// with `format` in `timeZone` — never as local time unless it says so.
        public struct FromPath: Sendable, Equatable, Codable {
            public let pattern: String
            public let format: String
            public let timeZone: String?

            public init(pattern: String, format: String, timeZone: String? = nil) {
                self.pattern = pattern
                self.format = format
                self.timeZone = timeZone
            }

            private enum CodingKeys: String, CodingKey {
                case pattern = "fromPath", format, timeZone
            }
        }

        public init(stringLiteral path: String) {
            self = .field(path)
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let path = try? container.decode(String.self) {
                self = .field(path)
            } else if let rule = try? container.decode(Formatted.self) {
                self = .formatted(rule)
            } else {
                self = .fromPath(try container.decode(FromPath.self))
            }
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .field(let path): try container.encode(path)
            case .fromPath(let rule): try container.encode(rule)
            case .formatted(let rule): try container.encode(rule)
            }
        }
    }

    /// Token counts by kind; a missing one counts 0. `total` stands in when
    /// a log keeps only the sum.
    public struct Tokens: Sendable, Equatable, Codable {
        public let input: String?
        public let output: String?
        public let cacheWrite: String?
        public let cacheRead: String?
        public let total: String?
        /// The log's input count already holds its cache reads, so they are
        /// taken out of it: input then means what it means everywhere else.
        public let inputIncludesCacheRead: Bool?
        /// The tokens the model reasoned with, which this log counts apart
        /// from its output (OpenCode's `reasoning`, Codex's
        /// `reasoning_output_tokens`): the model generated both, so they are
        /// added into `output`.
        public let reasoningOutput: String?

        public init(input: String? = nil, output: String? = nil, cacheWrite: String? = nil,
                    cacheRead: String? = nil, total: String? = nil, inputIncludesCacheRead: Bool? = nil,
                    reasoningOutput: String? = nil) {
            self.input = input
            self.output = output
            self.cacheWrite = cacheWrite
            self.cacheRead = cacheRead
            self.total = total
            self.inputIncludesCacheRead = inputIncludesCacheRead
            self.reasoningOutput = reasoningOutput
        }
    }
}

extension UsageLog.Records.Source {
    /// The JSON stays flat — `files` with `format`, `command`, or `sqlite` — so a
    /// definition written before the sum was one keeps its fingerprint and
    /// its kept days.
    init(from container: KeyedDecodingContainer<UsageLog.Records.CodingKeys>) throws {
        let command = try container.decodeIfPresent(CommandCall.self, forKey: .command)
        let sqlite = try container.decodeIfPresent(SQLiteCall.self, forKey: .sqlite)
        let files = try container.decodeIfPresent(String.self, forKey: .files)
        if let account = try container.decodeIfPresent(UsageLog.GatewayAccount.self, forKey: .gateway) {
            guard command == nil, sqlite == nil, files == nil else {
                throw DecodingError.dataCorruptedError(forKey: .gateway, in: container,
                    debugDescription: "What the gateway counts isn't read from a log as well.")
            }
            self = .gateway(account)
            return
        }
        switch (command, sqlite, files) {
        case (.some(let call), .none, .none):
            self = .command(call)
        case (.none, .some(let call), .none):
            self = .sqlite(call)
        case (.none, .none, .some(let glob)):
            self = .files(glob: glob, format: try container.decodeIfPresent(UsageLog.Format.self, forKey: .format) ?? .jsonLines)
        default:
            throw DecodingError.dataCorruptedError(forKey: .files, in: container,
                debugDescription: "A log is read from files, a command's answer or a database call — one of them, never more and never none.")
        }
    }
}

extension DataSources {
    /// A login's usage log, reading this platform's files or running this
    /// platform's commands. Its days are the person's, in their OS's zone (#565).
    /// With `scans`, a log read from `jsonLines` files keeps what it read in
    /// that folder, so the next process reads only what was appended since.
    public static func makeUsageLog(
        _ definition: UsageLog.Definition,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        scans: URL? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UsageLog {
        makeUsageLog(definition, platform: .current, environment: environment,
                     homeDirectory: homeDirectory, scans: scans, now: now)
    }

    static func makeUsageLog(
        _ definition: UsageLog.Definition,
        platform: Platform,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        scans: URL? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> UsageLog {
        let pathsEnvironment = pathEnvironment(platform: platform, homeDirectory: homeDirectory, environment: environment)
        let expand = { (path: String) in Paths.expand(path, homeDirectory: homeDirectory, environment: pathsEnvironment) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash = SHA256()
        // Other apps are read on their own, so they never change how these days were summed.
        // A command's answer is named by its command; a log's records by their path, a database's by its call.
        let source: UsageLog.Records.Source
        switch definition.records.source {
        case .command, .gateway:
            source = definition.records.source
        case .files(let glob, let format):
            source = .files(glob: Paths.fingerprintPath(glob, homeDirectory: homeDirectory, environment: pathsEnvironment),
                            format: format)
        case .sqlite(let call):
            source = .sqlite(SQLiteCall(path: PathPattern(Paths.fingerprintPath(call.path.description, homeDirectory: homeDirectory, environment: pathsEnvironment)),
                                        queries: call.queries))
        }
        // `provider` stays out: another fingerprint would drop the days kept from logs that are gone.
        let records = UsageLog.Records(source: source, shapes: definition.records.shapes)
        let own = UsageLog.Definition(records: records, sessionGap: definition.sessionGap)
        hash.update(data: (try? encoder.encode(own)) ?? Data())
        if case .files(let files, _) = definition.records.source {
            hash.update(data: Data(expand(files).utf8))
        }
        hash.update(data: Data("\(DayAggregator.summingVersion)\n".utf8))
        let fingerprint = hash.finalize().map { String(format: "%02x", $0) }.joined()
        // What a scan keeps is records, already timed in the person's zone: kept apart per zone.
        // A scan from before `provider` was read holds every provider's records, so it is another one.
        let provider = definition.records.provider.map { "\n\($0.is)\n\($0.named.joined(separator: "\n"))" } ?? ""
        let scanName = SHA256.hash(data: Data("\(fingerprint)\n\(platform.calendar.timeZone.identifier)\(provider)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        return UsageLog(
            definition: definition,
            reader: LogReader(definition.records, expand: expand, platform: platform,
                              homeDirectory: homeDirectory, environment: pathsEnvironment,
                              kept: scans?.appendingPathComponent(scanName + ".json")),
            calendar: platform.calendar,
            now: now,
            fingerprint: fingerprint
        )
    }
}
