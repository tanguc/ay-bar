import Observation

/// A request to open Settings on one pane, from outside the window.
@MainActor
@Observable
final class SettingsRoute {
    static let shared = SettingsRoute()

    private(set) var requested: SettingsSection?
    /// The provider the Providers pane should show, when one was asked for
    private(set) var provider: String?
    /// The Providers pane should open with the card that adds an account
    private(set) var addsAccount = false

    /// The setting to scroll to, when one was asked for
    private(set) var item: SettingsItem?

    func open(_ section: SettingsSection, provider: String? = nil, addsAccount: Bool = false, item: SettingsItem? = nil) {
        self.item = item
        self.provider = provider
        self.addsAccount = addsAccount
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

    func takeItem() -> SettingsItem? {
        defer { item = nil }
        return item
    }

    func takeAddsAccount() -> Bool {
        defer { addsAccount = false }
        return addsAccount
    }
}
