// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Quotas

/// Reads the end of a usage log again and again while someone looks at it.
///
/// Each read costs a stat per followed file plus the lines appended since the
/// last one, and the first read starts near the file's end. Listing the log's folder is the expensive part (Codex keeps a
/// file a session), so the list is kept for `relistAfter` seconds.
public actor UsageFollower {
    static let relistAfter: TimeInterval = 31

    private let log: UsageLog
    private let reader: JSONLinesReader
    private var files: [URL] = []
    private var listedAt: Date?

    init(log: UsageLog, reader: JSONLinesReader) {
        self.log = log
        self.reader = reader
    }

    /// The last `length` seconds, split by model.
    public func last(_ length: TimeInterval) async -> UsageSpan {
        let now = log.currentTime
        let interval = DateInterval(start: now.addingTimeInterval(-length), end: now)
        if listedAt.map({ now.timeIntervalSince($0) >= Self.relistAfter || now < $0 }) ?? true {
            files = LogFileFinder.files(matching: reader.glob, changedSince: interval.start)
            listedAt = now
        }
        let recent = await reader.records(in: files, since: interval.start).filter { $0.at >= interval.start && $0.at < interval.end }
        return log.spans(of: LogRecord.deduplicated(recent), in: [interval])[0]
    }

    /// Drops what it read, for when nobody is looking any more.
    public func forget() async {
        files = []
        listedAt = nil
        _ = await reader.records(in: [])
    }
}
