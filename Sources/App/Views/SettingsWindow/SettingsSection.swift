import Foundation

/// The panes of the Settings window, as the sidebar lists them.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case appearance
    case menuBar
    case providers
    case gateway
    case notify
    case syncAlerts
    case hooks
    case localAPI
    case logs
    case updates
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .menuBar: "Menu bar"
        case .providers: "Providers"
        case .notify: "Notify"
        case .syncAlerts: "Webhooks and iPhone"
        case .hooks: "Hooks"
        case .localAPI: "Local API"
        case .gateway: "Gateway"
        case .logs: "Logs"
        case .updates: "Updates"
        case .about: "About"
        }
    }

    /// Panes whose title or settings match. An empty filter matches everything.
    static func matching(filter: String) -> [SettingsSection] {
        let query = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return allCases }
        let found = Set(SettingsItem.matching(filter).map(\.section))
        return allCases.filter { found.contains($0) || $0.title.lowercased().contains(query) }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "circle.lefthalf.filled"
        case .menuBar: "menubar.rectangle"
        case .providers: "cpu"
        case .notify: "bell"
        case .syncAlerts: "arrow.clockwise"
        case .hooks: "arrow.turn.right.up"
        case .localAPI: "curlybraces"
        case .gateway: "point.3.connected.trianglepath.dotted"
        case .logs: "text.alignleft"
        case .updates: "arrow.down.to.line"
        case .about: "info.circle"
        }
    }
}

/// Sidebar groups, in display order.
enum SettingsSectionGroup: String, CaseIterable, Identifiable {
    case app
    case monitoring
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .app: "App"
        case .monitoring: "Monitoring"
        case .system: "System"
        }
    }

    var sections: [SettingsSection] {
        switch self {
        case .app: [.general, .appearance, .menuBar]
        case .monitoring: [.providers, .gateway, .notify, .syncAlerts, .hooks, .localAPI]
        case .system: [.logs, .updates, .about]
        }
    }
}
