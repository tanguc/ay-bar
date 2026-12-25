@testable import DataSources
import Foundation
import Providers
import Quotas
import Testing

/// Claude's usage history: each login's own gateway account, counted and
/// priced by the gateway, and Claude Desktop's own file beside it.
@MainActor
@Suite
struct ClaudeUsageHistoryTests {
    private let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    /// The plain login's gateway account and `auth_ref`, the SHA-256 of its name.
    private static let team = "claude-team.json"
    private static let teamRef = "680ba7f2244dac73708bf860e97441d49c5cd5856175b03a244319a0087b2e32"
    private static let work = "claude-work.json"
    private static let workRef = "46d79a7ac757419568146a2389b0ee3cf622f6fe142f7958e52576c700877628"

    private var added: ProviderAccountConfig {
        ProviderAccountConfig(accountId: "work", label: "", email: "work@example.com",
                              probeConfig: ["folder": home.appendingPathComponent("work-claude").path,
                                            "accountId": "work@example.com", "credentialService": "fixture-work",
                                            "gatewayAuth": Self.work])
    }

    private func counted() throws -> (Provider, GatewayThatCounts) {
        let gateway = try GatewayThatCounts(tokens: [Self.teamRef: 1500, Self.workRef: 3000])
        gateway.settings.setValue(Self.team, "gatewayAuth", forProvider: "claude")
        return (try gateway.provider("claude", accounts: [added]), gateway)
    }

    // MARK: - Each login is its own gateway account

    @Test func `should show each login what the gateway counted for its account, at the gateway's price`() async throws {
        let (provider, gateway) = try counted()
        let added = try #require(provider.accounts.first { !$0.isDefault })

        await provider.defaultAccount.usageHistory?.read()
        await added.usageHistory?.read()

        let own = try #require(provider.defaultAccount.usageHistory)
        #expect(own.report?.today.totalTokens == 1500)
        #expect(own.report?.today.totalCost == Decimal(string: "0.5"))
        #expect(own.report?.today.cachedSavings == Decimal(string: "0.5"))
        #expect(own.hasUsage)
        #expect(own.hasCost)
        #expect(own.follower() == nil)
        #expect(added.usageHistory?.report?.today.totalTokens == 3000)
        #expect(gateway.urls.allSatisfy { $0.host() == "gateway.test" && $0.path() == "/v1/usage/stats" })
        #expect(gateway.keys == ["Bearer client-key"])
    }

    @Test func `should ask the gateway for several logins in one question`() async throws {
        let (provider, gateway) = try counted()
        let total = UsageTotal(provider.accounts.compactMap(\.usageHistory))
        await total.gateway?.readWeek()
        #expect(total.report?.today.totalTokens == 4500)
        #expect(gateway.urls.count == 1)
    }

    @Test func `should follow another address from the next question on`() async throws {
        let (provider, gateway) = try counted()
        gateway.settings.setValue("http://other.test", "gatewayURL", forProvider: "claude")
        await provider.defaultAccount.usageHistory?.read()
        #expect(Set(gateway.urls.compactMap { $0.host() }) == ["other.test"])
    }

    @Test func `should have no history for a gateway account when there is no gateway to ask`() throws {
        let gateway = try GatewayThatCounts(tokens: [:])
        gateway.settings.setValue(Self.team, "gatewayAuth", forProvider: "claude")
        let provider = try ProviderFactory.make("claude", settings: gateway.settings, environment: { _ in nil }, keptUsage: gateway.folder)
        #expect(provider.usageHistory == nil)
    }

    @Test func `should drop an added login's usage history when the login is removed`() throws {
        let (provider, _) = try counted()
        let added = try #require(provider.accounts.first { !$0.isDefault })
        #expect(added.usageHistory != nil)

        provider.accounts.remove(added)

        #expect(added.usageHistory == nil)
    }

    @Test func `should name an added login by its gateway account's hash, and have no history without one`() throws {
        let definition = try ProviderFactory.builtIn("claude")
        let own = try #require(definition.usageHistory(forAccount: ["folder": "/tmp/work", "gatewayAuth": Self.work]))
        #expect(own.records.source == .gateway(.account(Self.workRef)))
        #expect(definition.usageHistory(forAccount: ["folder": "/tmp/work"]) == nil)
        #expect(definition.usageHistory(forAccount: [:]) == nil)
    }

    @Test func `should give the plain login no usage history until its gateway account is set`() throws {
        let definition = try ProviderFactory.builtIn("claude")
        #expect(definition.defaultAccountHistory == nil)
        let settings = InMemoryProviderSettings()
        settings.setValue(Self.team, "gatewayAuth", forProvider: "claude")
        let values = definition.defaultAccountValues(saved: { settings.value($0, forProvider: "claude") })
        #expect(values["gatewayAuth"] == Self.team)
        #expect(definition.usageHistory(forDefaultAccount: values)?.records.source == .gateway(.account(Self.teamRef)))
    }

    @Test func `should leave the Mac's other apps out of an added login's history`() throws {
        #expect(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.map(\.label) == ["Claude Desktop"])
        #expect(try ProviderFactory.builtIn("claude").usageHistory(forAccount: ["gatewayAuth": Self.work])?.otherApps == nil)
    }

    // MARK: - Claude Desktop's buddy-tokens.json (#198)

    private func desktop() async throws -> UsageHistory {
        let definition = try #require(try ProviderFactory.builtIn("claude").defaultAccountHistory(gatewayAuth: Self.team))
        var platform = Platform.current
        platform.applicationData = { home, _ in home.appendingPathComponent("Library/Application Support") }
        let fixturePlatform = platform
        let history = UsageHistory(definition, login: "claude", log: {
            DataSources.makeUsageLog($0, platform: fixturePlatform, environment: { _ in nil }, homeDirectory: home)
        })
        await history.read()
        return try #require(history.otherApps.first)
    }

    private func buddyTokens(_ body: String) throws {
        let dir = home.appendingPathComponent("Library/Application Support/Claude")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try body.write(to: dir.appendingPathComponent("buddy-tokens.json"), atomically: true, encoding: .utf8)
    }

    private static func day(daysAgo: Int = 0) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = DataSources.timeZone()
        return formatter.string(from: DataSources.calendar().date(byAdding: .day, value: -daysAgo, to: Date())!)
    }

    @Test func `should show Claude Desktop's tokens today as their own history, with no cost (#198)`() async throws {
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day())", "tokens": 74422}}"#)

        let desktop = try await desktop()

        #expect(desktop.label == "Claude Desktop")
        #expect(desktop.report?.today.totalTokens == 74_422)
        #expect(desktop.knowsCost == false)
    }

    @Test func `should count Claude Desktop's tokens as yesterday's, with nothing today yet, when it wrote them yesterday`() async throws {
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day(daysAgo: 1))", "tokens": 61210}}"#)

        let report = try #require(try await desktop().report)

        #expect(report.previous.totalTokens == 61_210)
        #expect(report.today.isEmpty)
    }

    @Test(arguments: [
        "{ nope",
        #"{"something-else": {}}"#,
        #"{"tokens-today": {"tokens": 100}}"#,
        #"{"tokens-today": {"date": "May 28 2026", "tokens": 100}}"#,
        #"{"tokens-today": {"date": "2026-02-30", "tokens": 100}}"#,
        #"{"tokens-today": {"date": "2099-12-31", "tokens": 100}}"#,
    ])
    func `should show nothing for Claude Desktop when its tokens file changes shape`(body: String) async throws {
        try buddyTokens(body)
        #expect(try await desktop().report == nil)
    }

    @Test(arguments: ["-5", "74422.5"])
    func `should show nothing for Claude Desktop when its token count is negative or fractional`(count: String) async throws {
        try buddyTokens(#"{"tokens-today": {"date": "\#(Self.day())", "tokens": \#(count)}}"#)
        #expect(try await desktop().report == nil)
    }

    @Test func `should show nothing for Claude Desktop when it isn't on this Mac`() async throws {
        #expect(try await desktop().report == nil)
    }

    @Test
    func `should count Claude Desktop tokens from the app data folder supplied to the factory`() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let appData = home.appendingPathComponent("Controlled App Data")
        let file = appData.appendingPathComponent("Claude/buddy-tokens.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"tokens-today":{"date":"2026-10-13","tokens":74422}}"#.utf8).write(to: file)
        // The old Mac location contains a different total, so choosing it is observable.
        try buddyTokens(#"{"tokens-today":{"date":"2026-10-13","tokens":123}}"#)
        var platform = Platform.current
        platform.applicationData = { _, _ in appData }
        let definition = try #require(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.first).definition
        let calendar = DataSources.calendar()
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 12)))
        // Log discovery filters by modification date; the date-only record is parsed in the person's zone.
        for fixture in [file, home.appendingPathComponent("Library/Application Support/Claude/buddy-tokens.json")] {
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: fixture.path)
        }
        let log = DataSources.makeUsageLog(definition, platform: platform, environment: { _ in nil },
                                          homeDirectory: home, now: { now })

        let today = try #require(await log.days(last: 1).first)
        #expect(today.totalTokens == 74_422)
        #expect(today.totalCost == 0)
        #expect(!log.knowsCost)
    }

    #if os(Windows)
    @Test(arguments: [nil, "", "redirected"] as [String?])
    func `should count Claude Desktop tokens from Windows app data including redirected APPDATA`(_ appDataValue: String?) async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let appData = appDataValue == "redirected"
            ? home.appendingPathComponent("Redirected App Data")
            : home.appendingPathComponent("AppData/Roaming")
        let file = appData.appendingPathComponent("Claude/buddy-tokens.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"tokens-today":{"date":"2026-10-13","tokens":61210}}"#.utf8).write(to: file)
        try buddyTokens(#"{"tokens-today":{"date":"2026-10-13","tokens":123}}"#)
        let environment: @Sendable (String) -> String? = { name in
            guard name == "APPDATA" else { return nil }
            return appDataValue == "redirected" ? appData.path : appDataValue
        }
        let definition = try #require(try ProviderFactory.builtIn("claude").usageHistory?.otherApps?.first).definition
        let calendar = DataSources.calendar()
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 12)))
        for fixture in [file, home.appendingPathComponent("Library/Application Support/Claude/buddy-tokens.json")] {
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: fixture.path)
        }
        let log = DataSources.makeUsageLog(definition, platform: .current, environment: environment,
                                          homeDirectory: home, now: { now })

        let today = try #require(await log.days(last: 1).first)
        #expect(today.totalTokens == 61_210)
        #expect(today.totalCost == 0)
    }
    #endif
}
