import Foundation
import Domain

/// The Webhooks card's words (design-concept/webhooks). The domain answers
/// with cases; what the person reads is here.
enum WebhookWords {
    static let title = "Webhooks"
    static let subtitle = "Send these alerts to Slack or a URL you own, as well as this Mac."
    static let add = "Add webhook"
    static let empty = "None yet. Add a Slack or JSON URL, and your alerts go there too."
    static let sendTest = "Test"
    static let edit = "Edit"
    static let cancel = "Cancel"
    static let remove = "Remove"
    static let save = "Save"
    static let urlLabel = "URL"
    static let urlPlaceholder = "https://hooks.slack.com/services/…"
    static let urlUnchanged = "Unchanged. Paste a new URL to replace it"
    static let nameLabel = "Name"
    static let namePlaceholder = "The URL's host"
    static let channelLabel = "Format"
    static let scopeLabel = "For"
    static let sendsLabel = "Events"
    static let quotaAlerts = "Quota alerts"
    static let statusAlerts = "Status alerts"
    static let statusAlertsHint = "When a login gets worse: running low, critically low, depleted"
    static let recap = "Weekly recap"
    static let recapHint = "When your week turns: the week that closed, across every provider"
    static let signedOutAlerts = "Signed-out alerts"
    static let signedOutAlertsHint = "When a login's sign-in ends: sign in again"
    static let inKeychain = "Stored in the Keychain, because a Slack URL carries a token. Never written to settings.json or a log."
    static let outsideKeychain = "This build can’t use the Keychain, so the URL is kept in ay-bar’s app credential store instead, not encrypted beyond your account’s file protection. A release build keeps it in the Keychain."
    static let listOutsideKeychain = "This build can’t use the Keychain, so these URLs are kept in the app credential store."

    /// Why the weekly recap hasn't gone out, `nil` when it doesn't wait.
    static func recapWaits(for providers: [String], names: [String: String]) -> String? {
        guard !providers.isEmpty else { return nil }
        let list = providers.map { names[$0] ?? $0 }.sorted().formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        return "The weekly recap waits: the usage of \(list) couldn't be read. ay-bar tries again."
    }

    static func editTitle(_ name: String) -> String { "Edit \(name)" }

    /// *Your percentages in Notify: 60%, 35%*.
    static func quotaAlertsHint(_ percents: [Int]) -> String {
        percents.isEmpty ? "Your percentages in Notify, none yet" : "Your percentages in Notify: " + percents.map { "\($0)%" }.joined(separator: ", ")
    }

    static func channel(_ channel: WebhookChannel) -> String {
        switch channel {
        case .slack: "Slack"
        case .json: "JSON"
        }
    }

    static func scope(_ scope: Webhook.Scope, names: [String: String]) -> String {
        switch scope {
        case .everyLogin: "Every login"
        case .provider(let id): names[id] ?? id
        }
    }

    static func sends(_ sends: Webhook.Sends) -> String {
        [sends.quotaAlerts ? quotaAlerts : nil, sends.statusAlerts ? statusAlerts : nil,
         sends.recap ? recap : nil,
         sends.signedOutAlerts ? signedOutAlerts : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func delivery(_ delivery: WebhookDelivery, now: Date) -> String {
        switch delivery {
        case .neverSent: "Nothing sent yet"
        case .sending: "Sending…"
        case .sent(let at): "Sent \(ago(at, now: now))"
        case .failed(let failure, _): "Failed, \(code(failure))"
        }
    }

    static func code(_ failure: WebhookFailure) -> String {
        switch failure {
        case .status(let status): "\(status)"
        case .timedOut: "timed out"
        case .unreachable: "unreachable"
        case .redirectedAway: "redirected"
        case .noURL: "no URL"
        }
    }

    static func failureHelp(_ failure: WebhookFailure) -> String {
        switch failure {
        case .status(404), .status(410): "The URL wasn’t found. It may be wrong or revoked."
        case .status(401), .status(403): "The URL refused it. Its token may be revoked."
        case .timedOut: "No answer within 10 seconds."
        case .unreachable: "The host couldn’t be reached."
        case .redirectedAway: "The URL sent it to another site, which ay-bar never follows."
        case .noURL: "Its URL is no longer kept. Edit it and paste the URL again."
        case .status: "The last send didn’t arrive."
        }
    }

    /// The line under a failure: what happens next.
    static func failure(_ failure: WebhookFailure) -> String {
        "\(failureHelp(failure)) The alert isn’t sent again. Check the URL, then send a test."
    }

    static func refusal(_ refusal: Webhooks.Refusal) -> String {
        switch refusal {
        case .address(.notAURL): "Paste a full URL, starting https://"
        case .address(.notHTTPS): "Use an https URL. Plain http is only for this Mac or your network."
        case .sendsNothing: "Tick at least one kind of alert."
        }
    }

    private static func ago(_ date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        return switch seconds {
        case ..<60: "just now"
        case ..<3600: "\(seconds / 60)m ago"
        case ..<86_400: "\(seconds / 3600)h ago"
        default: "\(seconds / 86_400)d ago"
        }
    }
}
