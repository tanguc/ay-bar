// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Testing
import AppKit
import Foundation
import Domain
@testable import Providers
@testable import AyBar

/// *Gateway logins*: the login watcher's file, read for broken logins. No
/// file says nothing, an old file says the watcher stopped, and only a
/// current one can mark a login broken.
@Suite @MainActor
struct GatewayLoginsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func file(updated: Date, items: String) -> Data {
        Data("""
        {"updated": \(updated.timeIntervalSince1970), "ok": false, "items": [\(items)]}
        """.utf8)
    }

    private let okProbe = """
    {"id": "probe:work", "kind": "probe", "label": "work sessions", "state": "ok", "reason": "", "hint": "login-work", "since": 1799990000.5}
    """
    private let failingProbe = """
    {"id": "probe:home", "kind": "probe", "label": "home sessions", "state": "failing", "reason": "HTTP 503 auth_unavailable", "hint": "login-home", "since": 1799999000.0}
    """
    private let deadCredential = """
    {"id": "credential:a", "kind": "credential", "label": "claude person@example.com", "state": "dead", "reason": "refresh token revoked", "since": 1799998000, "expires": 1800100000}
    """
    private let erroredGateway = """
    {"id": "gateway", "kind": "gateway", "label": "gateway", "state": "error", "reason": "connection refused"}
    """

    @Test func `should say nothing when there is no watcher file`() {
        #expect(GatewayLoginsState.reading(nil, now: now) == .silent)
    }

    @Test func `should say nothing when the file cannot be read as a report`() {
        #expect(GatewayLoginsState.reading(Data("not json".utf8), now: now) == .silent)
        #expect(GatewayLoginsState.reading(Data(#"{"items": []}"#.utf8), now: now) == .silent)
    }

    @Test func `should show no broken login when every login is ok`() {
        let state = GatewayLoginsState.reading(file(updated: now, items: okProbe), now: now)
        #expect(state == .current(broken: []))
        #expect(state.broken.isEmpty)
    }

    @Test func `should mark failing, dead and errored logins broken`() {
        let data = file(updated: now.addingTimeInterval(-60), items: [okProbe, failingProbe, deadCredential, erroredGateway].joined(separator: ","))
        let broken = GatewayLoginsState.reading(data, now: now).broken
        #expect(broken.map(\.id) == ["probe:home", "credential:a", "gateway"])
        #expect(broken[0].reason == "HTTP 503 auth_unavailable")
        #expect(broken[0].hint == "login-home")
        #expect(broken[0].since == Date(timeIntervalSince1970: 1_799_999_000))
        #expect(broken[1].hint == nil)
        #expect(broken[1].expires == Date(timeIntervalSince1970: 1_800_100_000))
        #expect(broken[2].since == nil)
    }

    @Test func `should not call a login broken for a state it does not know`() {
        let unknown = #"{"id": "probe:x", "label": "x", "state": "checking"}"#
        #expect(GatewayLoginsState.reading(file(updated: now, items: unknown), now: now).broken.isEmpty)
    }

    @Test func `should report a stopped watcher, not a broken login, when the file is over twenty minutes old`() {
        let updated = now.addingTimeInterval(-21 * 60)
        let state = GatewayLoginsState.reading(file(updated: updated, items: failingProbe), now: now)
        #expect(state == .stale(lastUpdate: updated))
        #expect(state.broken.isEmpty)
    }

    @Test func `should still trust a file written just under twenty minutes ago`() {
        let state = GatewayLoginsState.reading(file(updated: now.addingTimeInterval(-19 * 60), items: failingProbe), now: now)
        #expect(state.broken.count == 1)
    }

    @Test func `should pick up a login that breaks and one that recovers on the next read`() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gateway-logins-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "status.json")
        let logins = GatewayLogins(file: url, legacyFile: nil)

        logins.refresh(now: now)
        #expect(logins.state == .silent)

        try file(updated: now, items: failingProbe).write(to: url)
        logins.refresh(now: now)
        #expect(logins.broken.map(\.label) == ["home sessions"])

        try file(updated: now, items: okProbe).write(to: url)
        logins.refresh(now: now)
        #expect(logins.state == .current(broken: []))

        try FileManager.default.removeItem(at: url)
        logins.refresh(now: now)
        #expect(logins.state == .silent)
    }

    /// The watcher's file, and the accounts its pins reach
    @MainActor private final class Watched {
        let url = FileManager.default.temporaryDirectory.appending(path: "gateway-logins-\(UUID().uuidString).json")
        /// The pins whose account says that its plan ended
        var ended: Set<String> = []
        /// What a read of an account changes
        var onRead: () -> Void = {}
        private(set) var reads: [String] = []
        private(set) var told: [[String]] = []
        private(set) lazy var logins = GatewayLogins(file: url, legacyFile: nil, accounts: PinnedAccounts(
            hasEndedPlan: { [weak self] in self?.ended.contains($0) == true },
            read: { [weak self] in
                self?.reads.append($0)
                self?.onRead()
            }))

        /// The broken logins on show after a look at `data`, before any account was read
        func glance(_ data: Data, now: Date) throws -> [String] {
            logins.onChange = { [weak self] in self?.told.append($0.items.filter(\.isBroken).map(\.id)) }
            try data.write(to: url)
            logins.refresh(now: now)
            return logins.broken.map(\.id)
        }

        /// The same at the next look, once they were read
        func look(_ data: Data, now: Date) async throws -> [String] {
            _ = try glance(data, now: now)
            await logins.settle()
            return try glance(data, now: now)
        }

        deinit { try? FileManager.default.removeItem(at: url) }
    }

    private let otherProbe = """
    {"id": "probe:work", "kind": "probe", "label": "work sessions", "state": "dead", "reason": "HTTP 503 auth_unavailable: no auth available", "hint": "login-work"}
    """

    @Test func `should leave a login whose plan ended to its card, and keep one that is really broken`() async throws {
        let watched = Watched()
        watched.ended = ["home"]
        let both = file(updated: now, items: "\(failingProbe),\(otherProbe),\(deadCredential)")
        #expect(try await watched.look(both, now: now) == ["probe:work", "credential:a"])
        #expect(try await watched.look(file(updated: now, items: failingProbe), now: now).isEmpty)
        #expect(watched.told == [["probe:work", "credential:a"], []])
    }

    @Test func `should not call a login broken from a report older than its plan's return, but from a newer one`() async throws {
        let watched = Watched()
        watched.ended = ["home"]
        #expect(try await watched.look(file(updated: now, items: failingProbe), now: now.addingTimeInterval(200)).isEmpty)
        watched.ended = []
        #expect(try await watched.look(file(updated: now, items: failingProbe), now: now.addingTimeInterval(230)).isEmpty)
        #expect(try await watched.look(file(updated: now.addingTimeInterval(300), items: failingProbe), now: now.addingTimeInterval(310)) == ["probe:home"])
    }

    @Test func `should read the account of a login that broke before it says so, since its plan may have ended meanwhile`() async throws {
        let watched = Watched()
        #expect(try await watched.look(file(updated: now, items: okProbe), now: now).isEmpty)
        #expect(watched.reads.isEmpty)
        watched.onRead = { [unowned watched] in watched.ended = ["home"] }
        #expect(try await watched.look(file(updated: now.addingTimeInterval(300), items: failingProbe), now: now.addingTimeInterval(310)).isEmpty)
        #expect(watched.reads == ["home"])
        #expect(watched.told == [[]])
    }

    @Test func `should read the account of a really broken login once, not with every report`() async throws {
        let watched = Watched()
        for minutes in [0.0, 5, 10] {
            let at = now.addingTimeInterval(minutes * 60)
            #expect(try await watched.look(file(updated: at, items: failingProbe), now: at) == ["probe:home"])
        }
        #expect(watched.reads == ["home"])
        #expect(watched.told == [["probe:home"]])
    }

    @Test func `should find out that a login broke for good after its plan had ended`() async throws {
        let watched = Watched()
        watched.ended = ["home"]
        #expect(try await watched.look(file(updated: now, items: failingProbe), now: now).isEmpty)
        // nothing else reads an account that isn't in the menu bar
        watched.onRead = { [unowned watched] in watched.ended = [] }
        let next = now.addingTimeInterval(300), later = now.addingTimeInterval(600)
        #expect(try await watched.look(file(updated: next, items: failingProbe), now: next).isEmpty)
        #expect(try await watched.look(file(updated: later, items: failingProbe), now: later) == ["probe:home"])
        #expect(watched.told.last == ["probe:home"])
    }

    @Test func `should wait for the account no longer than two minutes`() throws {
        let watched = Watched()
        let data = file(updated: now, items: "\(failingProbe),\(deadCredential)")
        #expect(try watched.glance(data, now: now) == ["credential:a"])
        #expect(watched.told.isEmpty)
        #expect(try watched.glance(data, now: now.addingTimeInterval(130)) == ["probe:home", "credential:a"])
        #expect(watched.told == [["probe:home", "credential:a"]])
    }

    @Test func `should know an account by the pin that reaches it alone, and read only that one`() async {
        let fixture = PopoverFixture([("claude", [.init(name: "", quotas: [], hasNumbers: false)])], history: false)
        let accounts = fixture.products[0].accounts
        accounts.follow([GatewayLogin(file: "claude-0a1b2c3d-work@example.com.json", name: "work", email: "work@example.com"),
                         GatewayLogin(file: "claude-4e5f6a7b-home@example.com.json", name: "home", email: "home@example.com")])
        let home = accounts.first { $0.gatewayName == "home" }, work = accounts.first { $0.gatewayName == "work" }
        _ = home?.fail(UsageError.planEnded())
        let pinned = PinnedAccounts(of: fixture.monitor)
        #expect(pinned.hasEndedPlan("home") && !pinned.hasEndedPlan("work") && !pinned.hasEndedPlan("nobody"))

        await pinned.read("nobody")
        #expect(work?.lastError == nil)
        await pinned.read("work")
        #expect(work?.failuresInARow == 1 && home?.failuresInARow == 1)

        // no card says it while the account is paused
        home?.isPaused = true
        #expect(!pinned.hasEndedPlan("home"))
    }

    // shim test: remove with GatewayLogins.legacyFile
    @Test func `should read the watcher's file from before the rename only while the new one is missing`() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gateway-logins-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "status.json")
        let legacy = folder.appending(path: "legacy-status.json")
        let logins = GatewayLogins(file: url, legacyFile: legacy)

        try file(updated: now, items: failingProbe).write(to: legacy)
        logins.refresh(now: now)
        #expect(logins.broken.map(\.label) == ["home sessions"])

        try file(updated: now, items: okProbe).write(to: url)
        logins.refresh(now: now)
        #expect(logins.state == .current(broken: []))
    }

    @Test func `should name each broken login in the tooltip and nothing when all are fine`() {
        #expect(GatewayLoginWords.tooltip([]) == nil)
        #expect(GatewayLoginWords.tooltip(["home sessions"]) == "Login broken: home sessions")
        #expect(GatewayLoginWords.tooltip(["a", "b"]) == "Logins broken: a, b")
    }

    @Test func `should say since what time a login broke, with the day when not today`() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let today = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC
        #expect(GatewayLoginWords.since(today.addingTimeInterval(-25 * 60), now: today, calendar: calendar) == "since 07:35")
        #expect(GatewayLoginWords.since(today.addingTimeInterval(-26 * 3600), now: today, calendar: calendar) == "since Jan 14, 06:00")
    }

    @Test func `should add a plug to the menu bar only while a login is broken`() {
        var content = StatusItemLabelDriver.LabelContent(label: nil, fallbackStatus: .healthy, sessionPhase: nil, themeModeId: "dark")
        let fine = StatusItemLabelDriver.compose(content, theme: DarkTheme())
        content.brokenLogins = ["home sessions"]
        let broken = StatusItemLabelDriver.compose(content, theme: DarkTheme())
        #expect(fine.size.width == 29)
        #expect(broken.size.width == 46)
        #expect(content != StatusItemLabelDriver.LabelContent(label: nil, fallbackStatus: .healthy, sessionPhase: nil, themeModeId: "dark"))
    }
}
