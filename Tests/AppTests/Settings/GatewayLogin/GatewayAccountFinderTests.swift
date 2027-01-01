// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Domain
import Foundation
import Providers
import Testing
@testable import AyBar

/// Finding the gateway's Claude accounts, against a fake gateway
@Suite @MainActor
struct GatewayAccountFinderTests {
    private final class Gateway: @unchecked Sendable {
        var accounts: Result<[GatewayAccount], GatewayManagementError> = .success([work, personal])
        var pins: Result<[GatewayAccountPin], GatewayManagementError> = .success([])
        private(set) var calls = 0

        var asked: GatewayAccountFinder.Gateway {
            GatewayAccountFinder.Gateway(accounts: { _ in self.calls += 1; return try self.accounts.get() },
                                         pins: { _ in try self.pins.get() })
        }
    }

    private final class Keys: GatewayManagementKeyHolder {
        var gatewayAddress = "http://127.0.0.1:1"
        var failure: GatewayManagementError?
        private(set) var rejections = 0
        func managementConnection() -> Result<GatewayManagementConnection, GatewayManagementError> {
            if let failure { return .failure(failure) }
            return .success(GatewayManagementConnection(baseURL: URL(string: gatewayAddress)!, key: "k"))
        }
        func keyRejected() { rejections += 1 }
    }

    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    nonisolated static let work = GatewayAccount(id: "claude-0a1b2c3d-work@example.com.json", provider: "claude", email: "work@example.com")
    nonisolated static let personal = GatewayAccount(id: "claude-4e5f6a7b-personal@example.com.json", provider: "claude", email: "personal@example.com")

    /// Somebody with ay-gateway and a Claude Code nobody signed in to
    @MainActor private struct Mac {
        let fixture = PopoverFixture([("claude", [.init(name: "", quotas: [], hasNumbers: false)])], history: false)
        let gateway = Gateway()
        let keys = Keys()
        let clock = Clock()
        let finder: GatewayAccountFinder
        var provider: Provider { fixture.products[0] }
        var names: [String] { provider.accounts.map(\.displayName) }

        init(hasKeyFile: Bool = true) throws {
            let file = fixture.folder.appending(path: "gateway.json")
            try FileManager.default.createDirectory(at: fixture.folder, withIntermediateDirectories: true)
            if hasKeyFile { try Data(#"{"api_key":"client-key"}"#.utf8).write(to: file) }
            fixture.repository.setValue(file.path, "gatewayKeyFile", forProvider: "claude")
            let clock = clock
            finder = GatewayAccountFinder(monitor: fixture.monitor, gateway: gateway.asked,
                                          keys: keys, now: { clock.now })
        }

        func removeKeyFile() throws { try FileManager.default.removeItem(at: fixture.folder.appending(path: "gateway.json")) }
    }

    @Test func `should show the gateway's accounts, select one and read them`() async throws {
        let mac = try Mac()
        mac.gateway.pins = .success([GatewayAccountPin(name: "client", credentials: [Self.work.id])])

        await mac.finder.look()

        #expect(mac.names == ["client", "personal@example.com"])
        #expect(mac.fixture.monitor.lineup.map(\.displayName) == mac.names)
        #expect(mac.fixture.monitor.selectedLogin?.displayName == "client")
        #expect(mac.provider.accounts.allSatisfy { $0.lastError != nil }) // this fixture has no network
    }

    @Test func `should ask nothing without the gateway's key file`() async throws {
        let mac = try Mac(hasKeyFile: false)
        await mac.finder.look()
        #expect(mac.gateway.calls == 0)
        #expect(mac.provider.accounts.map(\.id) == ["claude"])
        #expect(!mac.finder.needsManagementKey)
    }

    @Test func `should change nothing while the gateway doesn't answer`() async throws {
        let mac = try Mac()
        await mac.finder.look()
        mac.gateway.accounts = .failure(.unreachable("down"))
        await mac.finder.look()
        #expect(mac.names.count == 2)

        // the names alone missing must not rename anything either
        mac.gateway.accounts = .success([])
        mac.gateway.pins = .failure(.malformedResponse)
        await mac.finder.look()
        #expect(mac.names.count == 2)
    }

    @Test func `should let go of an account the gateway let go, and of all when the gateway is gone from this Mac`() async throws {
        let mac = try Mac()
        await mac.finder.look()
        mac.gateway.accounts = .success([Self.personal])
        await mac.finder.look()
        #expect(mac.names == ["personal@example.com"])

        try mac.removeKeyFile()
        await mac.finder.look()
        #expect(mac.provider.accounts.map(\.id) == ["claude"])
    }

    @Test func `should say the management key is missing where the numbers would be`() async throws {
        let mac = try Mac()
        mac.keys.failure = .noKey
        await mac.finder.look()

        let account = mac.provider.accounts[0]
        let setup = mac.finder.setup(mac.fixture.monitor.setupNotice(of: account), for: account)
        #expect(setup.text.contains("Save its management key in Settings, Gateway"))
        #expect(mac.gateway.calls == 0)

        mac.keys.failure = nil
        await mac.finder.look()
        #expect(!mac.finder.needsManagementKey)
        #expect(mac.names.count == 2)
    }

    @Test func `should stop at a rejected key, which the gateway counts`() async throws {
        let mac = try Mac()
        mac.gateway.accounts = .failure(.rejectedKey)
        await mac.finder.look()
        #expect(mac.keys.rejections == 1)
        #expect(mac.finder.needsManagementKey)
    }

    @Test func `should look along with the refreshes, at most every 5 minutes`() async throws {
        let mac = try Mac()
        await mac.finder.look()
        mac.finder.follow()
        let calls = mac.gateway.calls

        await mac.fixture.monitor.refreshAll()
        await Task.yield()
        #expect(mac.gateway.calls == calls)

        mac.clock.now += GatewayAccountFinder.interval
        await mac.fixture.monitor.refreshAll()
        for _ in 0..<100 where mac.gateway.calls == calls { try await Task.sleep(for: .milliseconds(5)) }
        #expect(mac.gateway.calls == calls + 1)
    }

    @Test func `should bring back a removed account when somebody signs in again`() async throws {
        let mac = try Mac()
        await mac.finder.look()
        mac.provider.accounts.remove(mac.provider.accounts[0])
        await mac.finder.look()
        #expect(mac.names == ["personal@example.com"])
        await mac.finder.lookAfterSignIn()
        #expect(mac.names.count == 2)
    }

    @Test func `should discover every provider in one request without mixing their accounts`() async throws {
        let fixture = PopoverFixture([("claude", [.init(name: "", quotas: [], hasNumbers: false)]),
                                      ("codex", [.init(name: "", quotas: [], hasNumbers: false)]),
                                      ("antigravity", [.init(name: "", quotas: [], hasNumbers: false)])], history: false)
        let file = fixture.folder.appending(path: "gateway.json")
        try FileManager.default.createDirectory(at: fixture.folder, withIntermediateDirectories: true)
        try Data(#"{"api_key":"client-key"}"#.utf8).write(to: file)
        fixture.repository.setValue(file.path, "gatewayKeyFile", forProvider: "claude")
        let gateway = Gateway()
        let codex = GatewayAccount(id: "codex-a.json", provider: "codex", email: Self.work.email)
        let google = GatewayAccount(id: "antigravity-a.json", provider: "antigravity", email: Self.work.email)
        gateway.accounts = .success([Self.work, codex, google, GatewayAccount(id: "claude:apikey:1a2b", provider: "claude")])
        gateway.pins = .success([GatewayAccountPin(name: "ask-models", credentials: [codex.id])])
        let finder = GatewayAccountFinder(monitor: fixture.monitor, gateway: gateway.asked, keys: Keys())
        await finder.look()
        #expect(gateway.calls == 1)
        #expect(fixture.products[1].accounts.map(\.displayName) == [Self.work.email!])
        for (provider, expected) in zip(fixture.products, [Self.work, codex, google]) {
            #expect(provider.accounts.compactMap { provider.accounts.gatewayFile(of: $0) } == [expected.id])
        }
        gateway.accounts = .success([Self.work, codex.off, google])
        await finder.look()
        #expect(fixture.monitor.lineup.map(\.providerId) == ["claude", "antigravity"])
    }

    @Test func `should show an account that is off in the gateway as turned off, until it is on again`() async throws {
        let mac = try Mac()
        await mac.finder.look()
        let account = mac.provider.accounts[0]
        mac.gateway.accounts = .success([Self.work.off, Self.personal])

        await mac.finder.look()
        #expect(mac.names.count == 2)
        #expect(AccountState.of(account) == .turnedOff(lastNumbers: nil))
        #expect(mac.fixture.monitor.lineup.map(\.displayName) == ["personal@example.com"])

        mac.gateway.accounts = .success([Self.work, Self.personal])
        await mac.finder.look()
        #expect(!account.isTurnedOff)
        #expect(account.lastError != nil) // read again, and this fixture has no network
    }

    @Test func `should name an account after the pin that reaches it alone`() {
        let pins = [GatewayAccountPin(name: "both", credentials: ["claude-*.json"]),
                    GatewayAccountPin(name: "client", credentials: ["claude-0a1b2c3d-*.json"])]
        #expect(GatewayAccountFinder.logins([Self.work, Self.personal], pins: pins).map(\.name) == ["client", nil])
        let odd = GatewayAccount(id: "claude-a[1]@example.com.json", provider: "claude")
        let escaped = GatewayAccountPin(name: "odd", credentials: [#"claude-a\[1]@example.com.json"#])
        #expect(GatewayAccountFinder.logins([odd], pins: [escaped]).map(\.name) == ["odd"])
    }
}

private extension GatewayAccount {
    var off: GatewayAccount { GatewayAccount(id: id, provider: provider, email: email, disabled: true) }
}
