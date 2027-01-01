// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Domain
import Foundation
import Providers
import SwiftUI

/// What an account's card has to say: its numbers, or why there are none.
enum AccountState: Equatable {
    case numbers
    /// From before ay-bar started; the first read isn't back yet
    case kept(since: Date)
    /// Refreshes keep failing; the numbers are from before
    case old(since: Date, reason: String)
    /// The person stopped reading it
    case paused(lastNumbers: Date?)
    /// ay-gateway holds its sign-in and doesn't use it
    case turnedOff(lastNumbers: Date?)
    case signedOut(lastNumbers: Date?)
    /// The provider refuses it until somebody pays
    case planEnded(nextTry: Date?)
    /// The provider refuses it until its owner confirms the account there
    case needsVerification(page: URL?, nextTry: Date?)
    /// No tool or sign-in on this Mac yet
    case notSetUp
    /// The tool is there and answered that nobody signed in
    case notSignedIn
    case loading
    /// The gateway has the account and tells no limits of it
    case notReported
    case failed(reason: String, detail: String)

    @MainActor
    static func of(_ account: Account) -> AccountState {
        if account.isPaused { return .paused(lastNumbers: account.snapshot?.capturedAt) }
        if account.isTurnedOff { return .turnedOff(lastNumbers: account.snapshot?.capturedAt) }
        let failure = RefreshReport.of(account).failure
        // the plain login has never signed in here; an added one had to
        if account.needsSetup, account.isDefault || (account.lastError as? UsageError)?.meansSignedOut != true {
            guard (account.lastError as? UsageError)?.meansSignedOut == true else { return .notSetUp }
            // with a sign-in of its own, that is all it takes
            if account.signInCommand != nil { return .notSignedIn }
            guard let step = account.lastFailedStep, step != .lookup else { return .notSetUp }
            return .notSignedIn
        }
        if let error = account.lastError as? UsageError, error.meansSignedOut {
            return .signedOut(lastNumbers: account.snapshot?.capturedAt)
        }
        if case .planEnded(let retryAt)? = account.lastError as? UsageError { return .planEnded(nextTry: retryAt) }
        if case let .needsVerification(page, retryAt)? = account.lastError as? UsageError {
            return .needsVerification(page: page, nextTry: retryAt)
        }
        if let usage = account.snapshot {
            guard account.isFailing, let failure else {
                return account.showsKeptNumbers ? .kept(since: usage.capturedAt) : .numbers
            }
            return .old(since: usage.capturedAt, reason: failure.sentence)
        }
        if case .noData? = account.lastError as? UsageError, account.readsThroughGateway { return .notReported }
        // it stays said while the next try runs
        if let failure {
            return .failed(reason: failure.headline ?? "Unavailable", detail: failure.detail)
        }
        return .loading
    }

    /// Numbers on show that are not from now
    var hasOldNumbers: Bool {
        switch self {
        case .kept, .old, .paused, .turnedOff: true
        default: false
        }
    }

    /// Nothing was read since ay-bar started
    var awaitsNumbers: Bool {
        switch self {
        case .loading, .kept: true
        default: false
        }
    }

    /// Why there are no numbers, in the same words on every page; `nil`
    /// while there are some or the person paused it
    var words: String? {
        switch self {
        case .numbers, .kept, .old, .paused: nil
        case .turnedOff: GatewayAddAccountWords.turnedOff
        case .signedOut: "Signed out"
        case .planEnded: "Plan ended"
        case .needsVerification: "Needs verification"
        case .notSetUp: "Not set up"
        case .notSignedIn: "Not signed in"
        case .loading: "Getting the numbers"
        case .notReported: "Limits not reported"
        case .failed(let reason, _): reason
        }
    }

    /// What its badge says while it is refused; the card's own line then says what to do
    var refusal: String? {
        switch self {
        case .signedOut, .planEnded, .needsVerification: words
        default: nil
        }
    }

    var isPaused: Bool {
        if case .paused = self { true } else { false }
    }

    var isTurnedOff: Bool {
        if case .turnedOff = self { true } else { false }
    }

    /// Not read because of somebody's own choice or because nobody signed
    /// in yet, which is no fault
    var isIdle: Bool {
        switch self {
        case .paused, .turnedOff, .notSetUp, .notSignedIn: true
        default: false
        }
    }

    var isBroken: Bool {
        switch self {
        case .signedOut, .planEnded, .needsVerification, .failed, .old: true
        default: false
        }
    }
}

extension OverviewCard {
    /// Why a card with no numbers has none, over all its accounts: one still
    /// being read may bring some, a fault comes before one never set up, and
    /// *Not signed in* before *Not set up*, since a sign-in is all it takes.
    func missing(_ state: (Login) -> AccountState) -> AccountState {
        let states = logins.map(state).filter { $0.words != nil }
        return states.first { $0 == .loading } ?? states.first(where: \.isBroken)
            ?? states.first { $0 == .notSignedIn } ?? states.first ?? .numbers
    }
}

private extension UsageError {
    var meansSignedOut: Bool {
        switch self {
        case .authenticationRequired, .sessionExpired: true
        default: false
        }
    }
}

extension AccountTier {
    /// The plan beside a name: "Max 20x", "Pro"
    var planName: String {
        switch self {
        case .claudeMax: "Max"
        case .claudePro: "Pro"
        case .claudeApi: "API"
        case .custom(let name): name
        }
    }
}

extension AppThemeProvider {
    /// The dot before an account's name
    func dot(for status: QuotaStatus?, isBroken: Bool = false, isPaused: Bool = false) -> Color {
        if isBroken { return errorColor }
        if isPaused { return pausedDot }
        guard let status else { return blockEmpty }
        return status == .healthy ? dotHealthy : statusColor(for: status)
    }
}
