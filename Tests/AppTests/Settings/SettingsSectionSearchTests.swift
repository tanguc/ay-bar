import Testing
@testable import AyBar

@Suite
struct SettingsSectionSearchTests {
    @Test(arguments: ["native", "icon", "monochrome", "grayscale"])
    func `should find Menu bar when the person searches for icons`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.menuBar))
    }

    @Test(arguments: ["email", "account", "label"])
    func `should find Menu bar when the person searches for account labels`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.menuBar))
    }

    @Test(arguments: ["mcp", "model context protocol", "localhost", "127.0.0.1"])
    func `should find Local API when the person searches for the MCP server`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.localAPI))
    }
}

extension SettingsSectionSearchTests {
    @Test(arguments: ["webhook", "slack", "json"])
    func `should find Sync and alerts when the person searches for webhooks`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.syncAlerts))
    }
}

extension SettingsSectionSearchTests {
    @Test func `should find General when the person searches for claude-mem`() {
        #expect(SettingsSection.matching(filter: "claude-mem").contains(.general))
    }
}

extension SettingsSectionSearchTests {
    @Test(arguments: ["plugin", "archive", "account-scope", "management"])
    func `should find Gateway when the person searches for its plugins`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.gateway))
    }
}

extension SettingsSectionSearchTests {
    @Test(arguments: ["add account", "sign in", "oauth"])
    func `should find Gateway when the person searches for adding an account`(query: String) {
        #expect(SettingsSection.matching(filter: query).contains(.gateway))
    }
}

extension SettingsSectionSearchTests {
    @Test(arguments: SettingsItem.allCases)
    func `should find every setting by its title, in its pane`(item: SettingsItem) {
        #expect(SettingsItem.matching(item.title).contains(item))
        #expect(SettingsSection.matching(filter: item.title).contains(item.section))
    }

    @Test func `should list a setting named like the search before one that only has the word`() {
        #expect(SettingsItem.matching("warning").first == .warningColor || SettingsItem.matching("warning").first == .warningLevel)
        #expect(SettingsItem.matching("critical").first?.title.lowercased().hasPrefix("critical") == true)
    }

    @Test func `should find nothing when the search is empty or unknown`() {
        #expect(SettingsItem.matching("  ").isEmpty)
        #expect(SettingsItem.matching("zzzz").isEmpty)
    }

    @Test func `should list a provider named like the search first`() {
        let results = SettingsSearchResult.matching("claude", providers: [("codex", "Codex"), ("claude", "Claude")])
        #expect(results.first == .provider(id: "claude", name: "Claude"))
        #expect(!results.contains(.provider(id: "codex", name: "Codex")))
    }

    @Test func `should leave out a setting that has no row`() {
        let results = SettingsSearchResult.matching("runner", providers: [], isShown: { $0 != .runner })
        #expect(!results.contains(.setting(.runner)))
    }

    @MainActor
    @Test func `should offer the runner only with a theme that has one`() {
        #expect(!SettingsWindowView.isShown(.runner, theme: ThemeRegistry.shared.theme(for: "ay")))
        #expect(SettingsWindowView.isShown(.theme, theme: nil))
    }
}
