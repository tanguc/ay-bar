// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Testing
import Foundation
import Domain
import Infrastructure
@testable import AyBar

/// What the Gateway pane does with the gateway's answers
@Suite @MainActor
struct GatewayPluginsModelTests {
    private final class Gateway: GatewayManaging, @unchecked Sendable {
        var list = GatewayPluginList(pluginsEnabled: true, plugins: [])
        var required: Set<String>? = []
        var listError: GatewayManagementError?
        var switchError: GatewayManagementError?
        private(set) var listCalls = 0
        private(set) var switches: [(id: String, enabled: Bool, key: String)] = []

        func plugins(_ connection: GatewayManagementConnection) async throws -> GatewayPluginList {
            listCalls += 1
            if let listError { throw listError }
            return list
        }

        func requiredPluginIDs(_ connection: GatewayManagementConnection) async throws -> Set<String> {
            guard let required else { throw GatewayManagementError.malformedResponse }
            return required
        }

        func setPlugin(_ id: String, enabled: Bool, _ connection: GatewayManagementConnection) async throws {
            if let switchError { throw switchError }
            switches.append((id, enabled, connection.key))
            list = GatewayPluginList(pluginsEnabled: list.pluginsEnabled, plugins: list.plugins.map {
                $0.id == id ? GatewayPlugin(id: $0.id, registered: enabled, enabled: enabled) : $0
            })
        }
    }

    private final class Credentials: CredentialRepository, @unchecked Sendable {
        var values: [String: String] = [:]
        func save(_ value: String, forKey key: String) { values[key] = value }
        func get(forKey key: String) -> String? { values[key] }
        func delete(forKey key: String) -> Bool { values[key] = nil; return true }
        func exists(forKey key: String) -> Bool { values[key] != nil }
    }

    private let archiveOff = GatewayPlugin(id: "archive", registered: false, enabled: false)
    private let scope = GatewayPlugin(id: "account-scope")

    private func make(key: String? = "k", gateway: Gateway = Gateway()) -> (GatewayPluginsModel, Gateway, Credentials) {
        let credentials = Credentials()
        if let key { credentials.save(key, forKey: CredentialKey.gatewayManagementKey) }
        let model = GatewayPluginsModel(client: gateway, credentials: credentials,
                                        address: { "http://127.0.0.1:8317" }, settleDelay: .milliseconds(1))
        return (model, gateway, credentials)
    }

    @Test func `should ask for a key and call nothing while none is saved`() async {
        let (model, gateway, _) = make(key: nil)
        await model.refresh()
        #expect(model.phase == .failed(.noKey))
        #expect(gateway.listCalls == 0)
        #expect(!model.hasKey)
    }

    @Test func `should list the plugins once a key is saved`() async {
        let (model, gateway, _) = make(key: nil)
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [archiveOff, scope])
        model.saveKey("  secret \n")
        await model.refresh()
        #expect(model.phase == .loaded)
        #expect(model.list?.plugins.map(\.id) == ["archive", "account-scope"])
        #expect(model.hasKey)
    }

    @Test func `should switch a plugin on with the saved key and show the new state`() async {
        let (model, gateway, _) = make()
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [archiveOff])
        await model.refresh()
        await model.request(archiveOff, enabled: true)
        #expect(gateway.switches.map(\.id) == ["archive"])
        #expect(gateway.switches.first?.enabled == true)
        #expect(gateway.switches.first?.key == "k")
        #expect(model.list?.plugins.first?.state == .on)
    }

    @Test func `should not let a plugin the gateway requires be switched off`() async {
        let (model, gateway, _) = make()
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [scope])
        gateway.required = ["account-scope"]
        await model.refresh()
        #expect(model.isRequired(scope))
        #expect(!model.canSwitch(scope))
        await model.request(scope, enabled: false)
        #expect(gateway.switches.isEmpty)
    }

    @Test func `should ask first before switching off account-scope when the gateway would not say what it requires`() async {
        let (model, gateway, _) = make()
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [scope])
        gateway.required = nil
        await model.refresh()
        #expect(model.canSwitch(scope))
        await model.request(scope, enabled: false)
        #expect(model.pendingOff == scope)
        #expect(gateway.switches.isEmpty)
        await model.confirmOff()
        #expect(model.pendingOff == nil)
        #expect(gateway.switches.map(\.id) == ["account-scope"])
    }

    @Test func `should not ask before switching off a plugin that is not guarded`() async {
        let (model, gateway, _) = make()
        let tellme = GatewayPlugin(id: "tellme")
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [tellme])
        gateway.required = nil
        await model.refresh()
        await model.request(tellme, enabled: false)
        #expect(model.pendingOff == nil)
        #expect(gateway.switches.map(\.id) == ["tellme"])
    }

    @Test func `should not offer a switch for a plugin with no file`() async {
        let (model, gateway, _) = make()
        let ghost = GatewayPlugin(id: "ghost", path: "", registered: false, enabled: true)
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [ghost])
        await model.refresh()
        #expect(!model.canSwitch(ghost))
    }

    @Test func `should stop asking the gateway after it rejects the key, until a key is saved again`() async {
        let (model, gateway, _) = make()
        gateway.listError = .rejectedKey
        await model.refresh()
        #expect(model.phase == .failed(.rejectedKey))
        #expect(gateway.listCalls == 1)
        await model.refresh()
        await model.refresh()
        #expect(gateway.listCalls == 1)

        gateway.listError = nil
        model.saveKey("fixed")
        await model.refresh()
        #expect(gateway.listCalls == 2)
        #expect(model.phase == .loaded)
    }

    @Test func `should show a failed switch under the list and keep the list`() async {
        let (model, gateway, _) = make()
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [archiveOff])
        await model.refresh()
        gateway.switchError = .rejected(status: 500, message: "failed to save config")
        await model.request(archiveOff, enabled: true)
        #expect(model.switchError == .rejected(status: 500, message: "failed to save config"))
        #expect(model.list?.plugins.first?.state == .off)
        #expect(model.phase == .loaded)
    }

    @Test func `should forget the key and the list when the key is cleared`() async {
        let (model, gateway, credentials) = make()
        gateway.list = GatewayPluginList(pluginsEnabled: true, plugins: [archiveOff])
        await model.refresh()
        model.clearKey()
        #expect(!model.hasKey)
        #expect(model.list == nil)
        #expect(credentials.values[CredentialKey.gatewayManagementKey] == nil)
    }

    @Test func `should keep the key in the app credentials under its own name`() {
        let (model, _, credentials) = make(key: nil)
        model.saveKey("abc")
        #expect(credentials.values == ["gateway-management-key": "abc"])
    }
}

@Suite
struct GatewayPluginWordsTests {
    @Test func `should say why the gateway refused a remote caller`() {
        #expect(GatewayPluginWords.error(.forbidden("remote management disabled")).contains("allow-remote"))
    }

    @Test func `should say a banned address is banned and when it lapses`() {
        let text = GatewayPluginWords.error(.forbidden("IP banned due to too many failed attempts. Try again in 29m0s"))
        #expect(text.contains("banned"))
        #expect(text.contains("29m0s"))
    }

    @Test func `should say the gateway has no management key set`() {
        #expect(GatewayPluginWords.error(.forbidden("remote management key not set")).contains("secret-key"))
        #expect(GatewayPluginWords.error(.managementUnavailable).contains("secret-key"))
    }

    @Test func `should say a wrong key is wrong and that ay-bar stops asking`() {
        let text = GatewayPluginWords.error(.rejectedKey)
        #expect(text.contains("rejected"))
        #expect(text.contains("stops asking"))
    }

    @Test func `should never print the key`() {
        for error in [GatewayManagementError.noKey, .rejectedKey, .forbidden("x"), .unreachable("down")] {
            #expect(!GatewayPluginWords.error(error).contains("secret"))
        }
    }

    @Test func `should call a plugin the gateway requires required, and one with no file unavailable`() {
        let list = GatewayPluginList(pluginsEnabled: true, plugins: [])
        #expect(GatewayPluginWords.status(GatewayPlugin(id: "account-scope"), in: list, isRequired: true).contains("required"))
        #expect(GatewayPluginWords.status(GatewayPlugin(id: "ghost", path: "", registered: false), in: list, isRequired: false).contains("unavailable"))
        #expect(GatewayPluginWords.status(GatewayPlugin(id: "archive", registered: false, enabled: false), in: list, isRequired: false).hasSuffix("off"))
    }

    @Test func `should blame the gateway's plugin switch when plugin loading is off`() {
        let list = GatewayPluginList(pluginsEnabled: false, plugins: [])
        let plugin = GatewayPlugin(id: "archive", registered: false, enabled: true, effectiveEnabled: false)
        #expect(GatewayPluginWords.status(plugin, in: list, isRequired: false).contains("plugins.enabled"))
    }
}
