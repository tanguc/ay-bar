// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Observation
import Infrastructure

/// Which events this Mac shows a notification for (Settings → Notify). The
/// webhooks have choices of their own and never read these.
@MainActor
@Observable
final class NotificationChoices {
    enum Event: String, CaseIterable, Sendable {
        case depleted
        case loginBroken
        case loginWorksAgain
        case sessionWaiting

        /// The empty-quota notification is as old as the app, so it stays on.
        /// A session's question is on screen already, so that one is asked for.
        var isOnByDefault: Bool { self != .sessionWaiting }

        fileprivate var key: String { "alerts.\(rawValue)" }
    }

    static let shared = NotificationChoices()

    @ObservationIgnored private let store: JSONSettingsStore
    private var on: Set<Event>

    init(store: JSONSettingsStore = .shared) {
        self.store = store
        on = Set(Event.allCases.filter { Self.isOn($0, in: store) })
    }

    func isOn(_ event: Event) -> Bool { on.contains(event) }

    func set(_ event: Event, _ isOn: Bool) {
        if isOn { on.insert(event) } else { on.remove(event) }
        store.write(value: isOn, key: event.key)
    }

    /// The gateway logins last seen broken, so a relaunch doesn't tell them again
    var brokenLogins: [String]? {
        get { store.read(key: "alerts.brokenLogins") }
        set { store.write(value: newValue, key: "alerts.brokenLogins") }
    }

    /// The saved choice, for a caller off the main actor.
    nonisolated static func isOn(_ event: Event, in store: JSONSettingsStore = .shared) -> Bool {
        store.read(key: event.key) ?? event.isOnByDefault
    }
}
