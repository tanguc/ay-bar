// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Quotas

/// *What this tells you*: sentences worked out from the range on show. Each has
/// a condition that makes it worth saying, and none is said on a handful of calls.
public enum ModelFact: Sendable, Equatable {
    /// `model` costs `times` as much per request as `other`, the most used one.
    case dearer(model: String, times: Double, than: String)
    /// `model` handles `requests` of the requests for `cost` of the cost.
    case cheapWorker(model: String, requests: Double, cost: Double)
    /// `model` used `share` of the tokens of `account`, whose week is running low.
    case weighsOn(account: String, model: String, share: Double)
    /// What reading from the prompt cache saved against the input price.
    case cacheSaved(Decimal)

    /// Under this many requests a price per request says little about a model.
    static let enoughRequests = 20

    /// - Parameters:
    ///   - lines: the range by model, under short names.
    ///   - low: the account with the least of its week left, when that is low,
    ///     and its own lines over the same range.
    public static func from(_ lines: [ModelUsageLine], cacheSavings: Decimal,
                            low: (account: String, lines: [ModelUsageLine])?) -> [ModelFact] {
        var facts: [ModelFact] = []
        let known = lines.filter { !$0.model.isEmpty && ($0.spend.requests ?? 0) >= enoughRequests && $0.spend.cost > 0 }
        let requests = known.reduce(0) { $0 + ($1.spend.requests ?? 0) }
        let allCounted = lines.allSatisfy { $0.spend.requests != nil }
        let cost = double(lines.reduce(0) { $0 + $1.spend.cost })

        if let most = known.max(by: { ($0.spend.tokensWithCache, $1.model) < ($1.spend.tokensWithCache, $0.model) }),
           let base = most.spend.costPerRequest.map(double), base > 0,
           let dearest = known.max(by: { double($0.spend.costPerRequest ?? 0) < double($1.spend.costPerRequest ?? 0) }),
           dearest.model != most.model {
            let times = double(dearest.spend.costPerRequest ?? 0) / base
            if times >= 1.5 { facts.append(.dearer(model: dearest.model, times: times, than: most.model)) }
        }
        if allCounted, requests > 0, cost > 0 {
            let all = Double(lines.reduce(0) { $0 + ($1.spend.requests ?? 0) })
            let workers = known.map { line in
                (line.model, Double(line.spend.requests ?? 0) / all, double(line.spend.cost) / cost)
            }.filter { $0.1 >= 0.1 && $0.2 <= $0.1 / 3 }
            if let best = workers.max(by: { $0.1 < $1.1 }) {
                facts.append(.cheapWorker(model: best.0, requests: best.1, cost: best.2))
            }
        }
        if let low {
            let all = low.lines.reduce(0) { $0 + $1.spend.tokensWithCache }
            if all > 0, let top = low.lines.filter({ !$0.model.isEmpty })
                .max(by: { $0.spend.tokensWithCache < $1.spend.tokensWithCache }) {
                let share = Double(top.spend.tokensWithCache) / Double(all)
                // with one model the share is always 100% and says nothing
                if share >= 0.5, low.lines.count > 1 {
                    facts.append(.weighsOn(account: low.account, model: top.model, share: share))
                }
            }
        }
        if cacheSavings >= 1 { facts.append(.cacheSaved(cacheSavings)) }
        return facts
    }

    private static func double(_ amount: Decimal) -> Double { NSDecimalNumber(decimal: amount).doubleValue }
}
