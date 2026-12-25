import DataSources
import Foundation
import GatewayUsage
import Quotas
import Synchronization

/// The module's factory: definition → `Provider`, its data sources made live
/// by `DataSources.make`. The App composes with this and never names a worker.
public enum ProviderFactory {
    /// A built-in definition, shipped in this module's `Resources/Providers/`.
    public static func builtIn(_ id: String) throws -> ProviderDefinition {
        try ProviderDefinition.parse(try builtInData(id))
    }

    /// The built-in definition's JSON, as shipped.
    public static func builtInData(_ id: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: id, withExtension: "json") else {
            throw DefinitionError.missingFile(id)
        }
        return try Data(contentsOf: url)
    }

    /// Every built-in definition, by id — read once from `Resources/Providers/`.
    public static let builtInDefinitions: [String: ProviderDefinition] = {
        // `as URL`: Windows' Foundation still answers this with `NSURL`s.
        let urls = (Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []).map { $0 as URL }
        var definitions: [String: ProviderDefinition] = [:]
        for url in urls {
            guard let data = try? Data(contentsOf: url), let definition = try? ProviderDefinition.parse(data) else { continue }
            definitions[definition.id] = definition
        }
        return definitions
    }()

    /// The built-in definition a lineup id belongs to — `codex.<account>`
    /// belongs to `codex`. What screens that only hold an id use for a face.
    public static func builtInDefinition(forLineupId id: String) -> ProviderDefinition? {
        builtInDefinitions[id] ?? id.split(separator: ".", maxSplits: 1).first.flatMap { builtInDefinitions[String($0)] }
    }

    /// The custom definitions in use — what `definition(forLineupId:)` finds
    /// after the built-ins. Set when the app loads them, and on *Save* / *Delete*.
    private static let customDefinitions = Mutex<[String: ProviderDefinition]>([:])

    public static func register(custom definition: ProviderDefinition) {
        customDefinitions.withLock { $0[definition.id] = definition }
    }

    public static func unregister(custom id: String) {
        customDefinitions.withLock { $0[id] = nil }
    }

    /// The definition — built in, then custom — a lineup id belongs to.
    public static func definition(forLineupId id: String) -> ProviderDefinition? {
        if let builtIn = builtInDefinition(forLineupId: id) { return builtIn }
        let base = id.split(separator: ".", maxSplits: 1).first.map(String.init) ?? id
        return customDefinitions.withLock { $0[id] ?? $0[base] }
    }

    /// A mapping script shipped beside the built-in definitions.
    public static let builtInScripts: DataSources.ScriptSource = { file in
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.module.url(forResource: name, withExtension: ext.isEmpty ? "js" : ext) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// A provider on the real network, CLI, Keychain and file system, with
    /// its default login and every login in `accounts`.
    @MainActor
    public static func make(
        _ definition: ProviderDefinition,
        settings: any MultiAccountSettingsRepository,
        accounts: [ProviderAccountConfig] = [],
        secrets: (any SecretVault)? = nil,
        guestPasses: GuestPasses? = nil,
        usageHistory: UsageHistory? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        loginShell: (@Sendable (String) -> String?)? = nil,
        cloudWatch: (any CloudWatchClient)? = nil,
        priceCatalog: (any PriceCatalog)? = nil,
        loginsInUse: (any LoginsInUse)? = nil,
        gateways: UsageGateways? = nil,
        keptUsage: URL = keptUsageDirectory
    ) -> Provider {
        let gateway = gateways.map { Gateway(gateways: $0, settings: settings, definition: definition) }
        return Provider(
            definition: definition,
            settings: settings,
            accounts: accounts,
            makeDataSource: { source, login in
                DataSources.make(source, providerId: definition.id, scripts: builtInScripts, secrets: secrets?.scoped(to: login),
                                 environment: environment, loginShell: loginShell, cloudWatch: cloudWatch, priceCatalog: priceCatalog)
            },
            guestPasses: guestPasses,
            // The definition says how to read each login's logs; the default
            // login reads them where the vendor keeps them on this Mac, with
            // its own saved settings (a gateway account names its records).
            usageHistory: usageHistory ?? definition.usageHistory(forDefaultAccount: definition.defaultAccountValues(
                saved: { settings.value($0, forProvider: definition.id) }))
                .flatMap { history($0, login: definition.id, at: gateway, environment: environment, kept: keptUsage) },
            makeUsageHistory: { history($0, login: $1, at: gateway, environment: environment, kept: keptUsage) },
            loginsInUse: loginsInUse,
            vault: secrets
        )
    }

    /// The gateway a provider's logins are at: its own `gatewayURL` and key
    /// file, or the ones Claude's page holds, where most people set them.
    /// Never one of each: a key goes only to the address it was set for.
    /// A login may name others, which are asked beside it.
    @MainActor
    private struct Gateway {
        let gateways: UsageGateways
        let settings: any MultiAccountSettingsRepository
        let definition: ProviderDefinition

        func usage(of account: UsageLog.GatewayAccount, and others: [UsageLog.OtherGateway], login: String) -> AccountsUsage {
            let (settings, definition) = (settings, definition)
            func saved(_ id: String, _ page: String) -> String? {
                settings.value(id, forProvider: page).map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
            }
            func page() -> (address: String?, file: String?) {
                let own = (address: saved("gatewayURL", definition.id), file: saved("gatewayKeyFile", definition.id))
                if definition.id != "claude", own.address != nil || own.file != nil {
                    // the key file's default is the one Claude's page uses, so here it has to be set
                    return (own.address ?? definition.setting("gatewayURL")?.default, own.file)
                }
                return (saved("gatewayURL", "claude") ?? definition.setting("gatewayURL")?.default,
                        saved("gatewayKeyFile", "claude") ?? definition.setting("gatewayKeyFile")?.default)
            }
            func member(_ account: UsageLog.GatewayAccount) -> UsageMember.Account {
                switch account {
                case .account(let ref): .ref(ref)
                case .upstreamHost(let host): .host(host)
                }
            }
            // without a key file of its own it says so, and gets no other's key
            let others = others.map { other in
                UsageMember.Other(UsageGateway(address: other.address, keyFile: other.keyFile.isEmpty ? "" : DataSources.expandPath(other.keyFile)),
                                  member(other.account))
            }
            return gateways.usage(of: [UsageMember(id: login, account: member(account), others: others, isSetUp: {
                definition.id != "claude" && (saved("gatewayURL", definition.id) ?? saved("gatewayKeyFile", definition.id)) != nil
            }) {
                let page = page()
                // without a key file every question says that the key is missing
                return page.address.map { UsageGateway(address: $0, keyFile: page.file.map { DataSources.expandPath($0) } ?? "") }
            }])
        }
    }

    /// A login's usage history: what the gateway counted, or its logs on this Mac, their closed days kept under its lineup id,
    /// and what its logs' scans read kept beside them, so a new process reads
    /// only what was appended since the last one.
    @MainActor
    private static func history(_ definition: UsageLog.Definition, login: String, at gateway: Gateway?,
                                environment: @escaping @Sendable (String) -> String?, kept: URL) -> UsageHistory? {
        var counted: AccountsUsage?
        if case .gateway(let account) = definition.records.source {
            guard let gateway else { return nil }
            counted = gateway.usage(of: account, and: definition.otherGateways, login: login)
        }
        return UsageHistory(definition, login: login, gateway: counted,
                     log: { DataSources.makeUsageLog($0, environment: environment, scans: kept.appendingPathComponent("scans", isDirectory: true)) },
                     ledger: { DayLedger(store: FileLedgerStore(directory: kept), key: $0) })
    }

    /// Where kept days live, and under `scans/` what each log's scans read.
    /// A test passes its own folder: this one is the person's.
    public static let keptUsageDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".aybar/usage-history", isDirectory: true)

    /// A built-in provider by id — `ProviderFactory.make("codex", settings:)`.
    @MainActor
    public static func make(
        _ id: String,
        settings: any MultiAccountSettingsRepository,
        accounts: [ProviderAccountConfig] = [],
        secrets: (any SecretVault)? = nil,
        guestPasses: GuestPasses? = nil,
        usageHistory: UsageHistory? = nil,
        environment: @escaping @Sendable (String) -> String? = { ProcessInfo.processInfo.environment[$0] },
        cloudWatch: (any CloudWatchClient)? = nil,
        priceCatalog: (any PriceCatalog)? = nil,
        loginsInUse: (any LoginsInUse)? = nil,
        gateways: UsageGateways? = nil,
        keptUsage: URL = keptUsageDirectory
    ) throws -> Provider {
        make(try builtIn(id), settings: settings, accounts: accounts, secrets: secrets, guestPasses: guestPasses,
             usageHistory: usageHistory, environment: environment,
             cloudWatch: cloudWatch, priceCatalog: priceCatalog, loginsInUse: loginsInUse, gateways: gateways, keptUsage: keptUsage)
    }
}
