// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Quotas

/// The gateway's totals object: what some attempts used and cost.
public struct UsageCounts: Equatable, Sendable {
    public var requests = 0
    public var failed = 0
    public var input = 0
    public var output = 0
    public var cacheRead = 0
    public var cacheWrite = 0
    /// Tokens the provider gave no kind for
    public var other = 0
    /// At list price; `nil` when the answer has none
    public var cost: Decimal?
    public var cacheSavings: Decimal = 0
    /// Attempts with tokens that are not in `cost`
    public var unpriced = 0
    public var workingSeconds: Double = 0
    public var sessions = 0
    /// How long a stretch it is, on the stream's `recent`
    public var seconds: Double?

    public init() {}

    public var spend: Spend {
        Spend(inputTokens: input, outputTokens: output, cacheCreationTokens: cacheWrite, cacheReadTokens: cacheRead,
              totalTokens: input + output + other, cost: cost ?? 0, requests: requests,
              unpriced: unpriced)
    }

    /// Nothing but failures or refusals counts as nothing.
    public var isEmpty: Bool { spend.isNothing }

    /// This, as one day split by model.
    public func day(_ date: Date, models: [ModelUsageLine]) -> DailyUsageStat {
        DailyUsageStat(date: date, totalCost: cost ?? 0, totalTokens: input + output + other, workingTime: workingSeconds,
                       sessionCount: sessions, inputTokens: input, outputTokens: output, cacheCreationTokens: cacheWrite,
                       cacheReadTokens: cacheRead, cachedSavings: cacheSavings, lines: models)
    }
}

extension UsageCounts: Decodable {
    enum CodingKeys: String, CodingKey {
        case requests, failed, input = "input_tokens", output = "output_tokens", cacheRead = "cache_read_tokens"
        case cacheWrite = "cache_write_tokens", other = "other_tokens", cost = "cost_usd"
        case cacheSavings = "cache_savings_usd", unpriced = "unpriced_requests"
        case workingSeconds = "working_seconds", sessions, seconds
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        func count(_ key: CodingKeys) throws -> Int { try fields.decodeIfPresent(WireCount.self, forKey: key)?.value ?? 0 }
        requests = try count(.requests)
        failed = try count(.failed)
        input = try count(.input)
        output = try count(.output)
        cacheRead = try count(.cacheRead)
        cacheWrite = try count(.cacheWrite)
        other = try count(.other)
        cost = try fields.decodeIfPresent(WireMoney.self, forKey: .cost)?.value
        cacheSavings = try fields.decodeIfPresent(WireMoney.self, forKey: .cacheSavings)?.value ?? 0
        unpriced = try count(.unpriced)
        workingSeconds = Double(try count(.workingSeconds))
        sessions = try count(.sessions)
        seconds = try fields.decodeIfPresent(WireCount.self, forKey: .seconds).map { Double($0.value) }
    }
}

/// A count from outside. Held to a range whose sums can't overflow an `Int`:
/// one answer has 10,000 of them at most, of five kinds of tokens.
struct WireCount: Decodable {
    let value: Int

    init(from decoder: Decoder) throws {
        let number = try decoder.singleValueContainer().decode(Double.self)
        value = number.isFinite ? Int(min(max(number, 0), 1e13)) : 0
    }
}

/// `"1.234567"`, or the bare number a series has. Never by way of a `Double`,
/// so no cent is lost. `Decimal` would read `12abc` as 12.
struct WireMoney: Decodable {
    let value: Decimal

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try? container.decode(String.self)
        guard text.map(Self.isAmount) ?? true,
              let value = try text.map({ Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }) ?? container.decode(Decimal.self),
              value.isFinite else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a decimal")
        }
        self.value = value
    }

    /// `-12.5`: digits, and more of them after a point
    private static func isAmount(_ text: String) -> Bool {
        let parts = (text.first == "-" ? text.dropFirst() : text[...]).utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        return parts.count <= 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { (48...57).contains($0) } }
    }
}

/// The same fields over time, one value per bucket.
struct UsageSeries: Decodable, Sendable {
    private let columns: [UsageCounts.CodingKeys: [Int]]
    private let cost: [Decimal]?
    private let savings: [Decimal]?

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: UsageCounts.CodingKeys.self)
        var columns: [UsageCounts.CodingKeys: [Int]] = [:]
        for key: UsageCounts.CodingKeys in [.requests, .failed, .input, .output, .cacheRead, .cacheWrite, .other, .unpriced,
                                            .workingSeconds, .sessions] {
            columns[key] = try fields.decodeIfPresent([WireCount].self, forKey: key)?.map(\.value)
        }
        self.columns = columns
        cost = try fields.decodeIfPresent([WireMoney].self, forKey: .cost)?.map(\.value)
        savings = try fields.decodeIfPresent([WireMoney].self, forKey: .cacheSavings)?.map(\.value)
    }

    /// Whether every list has a value for each of `count` buckets.
    func covers(_ count: Int) -> Bool {
        columns.values.allSatisfy { $0.count == count } && (cost.map { $0.count == count } ?? true)
            && (savings.map { $0.count == count } ?? true)
    }

    /// Ask `covers` first.
    func counts(at index: Int) -> UsageCounts {
        func value(_ key: UsageCounts.CodingKeys) -> Int { columns[key]?[index] ?? 0 }
        var counts = UsageCounts()
        counts.requests = value(.requests)
        counts.failed = value(.failed)
        counts.input = value(.input)
        counts.output = value(.output)
        counts.cacheRead = value(.cacheRead)
        counts.cacheWrite = value(.cacheWrite)
        counts.other = value(.other)
        counts.unpriced = value(.unpriced)
        counts.workingSeconds = Double(value(.workingSeconds))
        counts.sessions = value(.sessions)
        counts.cost = cost?[index]
        counts.cacheSavings = savings?[index] ?? 0
        return counts
    }
}
