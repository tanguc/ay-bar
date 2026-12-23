import Foundation
import Infrastructure

/// Tells once that a gateway login broke, with the command that fixes it, and
/// once that it works again. What was told is kept in memory: a login still
/// broken after a relaunch is told once more, as for a quota.
@MainActor
final class GatewayLoginAlerts {
    struct Message: Equatable {
        let title: String
        let body: String
    }

    private var broken: [String: String] = [:]
    private let isOn: (NotificationChoices.Event) -> Bool
    private let name: (String) -> String
    private let shown: (String) -> String
    private let send: (Message) -> Void

    /// - Parameters:
    ///   - name: what a login is called, never its whole email
    ///   - shown: how other words are printed, masked when emails are hidden
    init(isOn: @escaping (NotificationChoices.Event) -> Bool, name: @escaping (String) -> String,
         shown: @escaping (String) -> String,
         send: @escaping (Message) -> Void) {
        self.isOn = isOn
        self.name = name
        self.shown = shown
        self.send = send
    }

    /// A watcher that is missing or stopped says nothing about any login, so
    /// what was told stands until it reports again.
    func review(_ state: GatewayLoginsState) {
        guard case let .current(broken: items) = state else { return }
        let now = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in items where broken[item.id] == nil {
            broken[item.id] = item.label
            guard isOn(.loginBroken) else { continue }
            let fix = item.hint.map { "To fix it: \($0)" }
            send(Message(title: "\(name(item.label)) login broken",
                         body: [shown(item.reason), fix].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")))
        }
        for (id, label) in broken where now[id] == nil {
            broken[id] = nil
            guard isOn(.loginWorksAgain) else { continue }
            send(Message(title: "\(name(label)) login works again", body: "ay-gateway can use it again."))
        }
    }
}
