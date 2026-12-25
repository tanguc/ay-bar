import Foundation

/// WHAT A PART OF A DAY SPENT — its tokens by kind and what they cost. The
/// one thing a model's line and a project's line both hold, so adding two
/// up and reading one in a unit are written once (CANONICAL §5, `Spend`).
///
/// It encodes flat — its counts beside the line's own key — so a kept line
/// reads as it was written before it held a `Spend`.
public struct Spend: Sendable, Equatable, Codable {
    public let inputTokens: Int
    public let outputTokens: Int
    public let cacheCreationTokens: Int
    public let cacheReadTokens: Int
    /// The day's token meaning — input and output, or the log's own total
    /// when it keeps only that.
    public let totalTokens: Int
    public let cost: Decimal
    /// How many model calls it took. `nil` when that isn't known: a log that
    /// keeps one record a session, or a day kept before calls were counted.
    public let requests: Int?
    /// How many of them have no known price, so their cost is missing in
    /// `cost`. `nil` when there are none, and then never written down.
    public let unpriced: Int?

    public init(inputTokens: Int = 0, outputTokens: Int = 0, cacheCreationTokens: Int = 0,
                cacheReadTokens: Int = 0, totalTokens: Int = 0, cost: Decimal = 0, requests: Int? = nil,
                unpriced: Int? = nil) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.cacheReadTokens = cacheReadTokens
        self.totalTokens = totalTokens
        self.cost = cost
        self.requests = requests
        self.unpriced = unpriced.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Everything that cost something here has no known price, which is not
    /// the same as free.
    public var isCostUnknown: Bool { cost == 0 && unpriced != nil }

    /// Every token, cache writes and reads included: what the cards call tokens.
    public var tokensWithCache: Int { totalTokens + cacheCreationTokens + cacheReadTokens }

    /// What one call with a known price cost on average, `nil` when the
    /// calls aren't known.
    public var costPerRequest: Decimal? {
        guard let requests, requests > unpriced ?? 0 else { return nil }
        return cost / Decimal(requests - (unpriced ?? 0))
    }

    /// Nothing spent — what a sum starts from.
    public static let none = Spend(requests: 0)

    /// No token and no cost, whatever is known of its calls.
    public var isNothing: Bool {
        inputTokens == 0 && outputTokens == 0 && cacheCreationTokens == 0 && cacheReadTokens == 0
            && totalTokens == 0 && cost == 0
    }

    var withoutRequests: Spend {
        Spend(inputTokens: inputTokens, outputTokens: outputTokens, cacheCreationTokens: cacheCreationTokens,
              cacheReadTokens: cacheReadTokens, totalTokens: totalTokens, cost: cost, unpriced: unpriced)
    }

    /// Two spends as one: every count and the cost added, so a sum over
    /// days never drops a field a day holds.
    public static func + (lhs: Spend, rhs: Spend) -> Spend {
        Spend(inputTokens: lhs.inputTokens + rhs.inputTokens,
              outputTokens: lhs.outputTokens + rhs.outputTokens,
              cacheCreationTokens: lhs.cacheCreationTokens + rhs.cacheCreationTokens,
              cacheReadTokens: lhs.cacheReadTokens + rhs.cacheReadTokens,
              totalTokens: lhs.totalTokens + rhs.totalTokens,
              cost: lhs.cost + rhs.cost,
              requests: both(lhs.requests, rhs.requests, +),
              unpriced: (lhs.unpriced ?? 0) + (rhs.unpriced ?? 0))
    }

    /// What remains of a whole once a part is taken: every count and the
    /// cost less the part's.
    public static func - (whole: Spend, part: Spend) -> Spend {
        Spend(inputTokens: whole.inputTokens - part.inputTokens,
              outputTokens: whole.outputTokens - part.outputTokens,
              cacheCreationTokens: whole.cacheCreationTokens - part.cacheCreationTokens,
              cacheReadTokens: whole.cacheReadTokens - part.cacheReadTokens,
              totalTokens: whole.totalTokens - part.totalTokens,
              cost: whole.cost - part.cost,
              requests: both(whole.requests, part.requests, -),
              unpriced: (whole.unpriced ?? 0) - (part.unpriced ?? 0))
    }

    /// A count is known only when both sides know theirs.
    private static func both(_ lhs: Int?, _ rhs: Int?, _ join: (Int, Int) -> Int) -> Int? {
        guard let lhs, let rhs else { return nil }
        return join(lhs, rhs)
    }

    /// The spend in `unit`: its cost, its tokens, or its cache tokens.
    public func value(in unit: Days.Unit) -> Double {
        switch unit {
        case .cost: NSDecimalNumber(decimal: cost).doubleValue
        case .tokens: Double(totalTokens)
        case .cache: Double(cacheCreationTokens + cacheReadTokens)
        }
    }
}
