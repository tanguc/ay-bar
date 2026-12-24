// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Quotas

/// *Which model to use now*: one account and model per kind of work, picked
/// from the limits the accounts report, and what to stay away from.
///
/// The rule, in full:
/// - A kind of work has an order of Claude families. The first family with an
///   account that has room wins.
/// - An account is a candidate when it used the family in the last thirty days
///   or reports a limit for it, so a model a plan may not include is never named.
/// - Its room is its tightest limit among 5-hour, weekly and the model's own.
///   At or under the critical level it is out.
/// - An account that lasts until its reset beats one that doesn't, then the
///   one with more left wins.
public struct ModelAdvice: Sendable, Equatable {
    public enum Work: String, Sendable, CaseIterable {
        case hard, everyday, quick

        var families: [String] {
            switch self {
            case .hard: ["mythos", "fable", "opus"]
            case .everyday: ["opus", "sonnet"]
            case .quick: ["haiku", "sonnet"]
            }
        }
    }

    public struct Pick: Sendable, Equatable, Identifiable {
        public let work: Work
        public let model: String
        public let account: String
        /// The limit it will meet first.
        public let quota: UsageQuota
        public let forecast: Forecast?
        public var id: Work { work }
    }

    public struct Avoid: Sendable, Equatable, Identifiable {
        /// Set when only this model is out on the account.
        public let model: String?
        public let account: String
        public let quota: UsageQuota
        public let forecast: Forecast?
        public var id: String { account + (model ?? "") }
    }

    public let picks: [Pick]
    public let avoid: [Avoid]

    public var isEmpty: Bool { picks.isEmpty && avoid.isEmpty }

    /// - Parameter levels: where the person says low and nearly gone start.
    public init(_ accounts: [AccountLimits], levels: StatusLevels = .standard, at now: Date) {
        picks = Work.allCases.compactMap { work in
            for family in work.families {
                if let pick = Self.pick(work, family: family, from: accounts, levels: levels, at: now) { return pick }
            }
            return nil
        }
        avoid = accounts.flatMap { account -> [Avoid] in
            let isOut = { (quota: UsageQuota) in
                switch quota.status(at: levels) {
                case .healthy: false
                case .warning: quota.forecast(at: now)?.outlastsReset == false
                case .critical, .depleted: true
                }
            }
            if let worst = account.shared(at: now).filter(isOut).min() {
                return [Avoid(model: nil, account: account.name, quota: worst, forecast: worst.forecast(at: now))]
            }
            return account.current(at: now).compactMap { quota in
                guard case .modelSpecific(let name) = quota.quotaType, isOut(quota) else { return nil }
                return Avoid(model: name.capitalized, account: account.name, quota: quota, forecast: quota.forecast(at: now))
            }
        }.sorted { ($0.quota.percentRemaining, $0.account) < ($1.quota.percentRemaining, $1.account) }
    }

    private static func pick(_ work: Work, family: String, from accounts: [AccountLimits], levels: StatusLevels,
                             at now: Date) -> Pick? {
        // the newest version anyone here used, so the row names a real model
        let model = accounts.flatMap(\.models).filter { $0.lowercased().contains(family) }
            .max { $0.compare($1, options: .numeric) == .orderedAscending } ?? family.capitalized
        let candidates = accounts.compactMap { account -> Pick? in
            let own = account.own(of: family, at: now)
            guard own != nil || account.models.contains(where: { $0.lowercased().contains(family) }) else { return nil }
            let limits = account.shared(at: now) + (own.map { [$0] } ?? [])
            guard let tightest = limits.min(), tightest.status(at: levels) < .critical else { return nil }
            return Pick(work: work, model: model, account: account.name, quota: tightest,
                        forecast: limits.compactMap { $0.forecast(at: now) }.first { !$0.outlastsReset }
                            ?? tightest.forecast(at: now))
        }
        return candidates.max { lhs, rhs in
            let (left, right) = (lhs.forecast?.outlastsReset ?? true, rhs.forecast?.outlastsReset ?? true)
            if left != right { return right }
            if lhs.quota.percentRemaining != rhs.quota.percentRemaining {
                return lhs.quota.percentRemaining < rhs.quota.percentRemaining
            }
            return lhs.account > rhs.account
        }
    }
}
