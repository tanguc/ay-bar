import Observation

/// A request to open Settings on one pane, from outside the window.
@MainActor
@Observable
final class SettingsRoute {
    static let shared = SettingsRoute()

    private(set) var requested: SettingsSection?
    /// The provider the Providers pane should show, when one was asked for
    private(set) var provider: String?

    func open(_ section: SettingsSection, provider: String? = nil) {
        self.provider = provider
        requested = section
    }

    /// The pane asked for, once: the window takes it and the request is spent.
    func take() -> SettingsSection? {
        defer { requested = nil }
        return requested
    }

    func takeProvider() -> String? {
        defer { provider = nil }
        return provider
    }
}
