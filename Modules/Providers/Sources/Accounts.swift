import DataSources
import Diagnostics
import Foundation
import Observation
import Quotas

/// *The Accounts card* — a provider's logins, in the order the person put
/// them, and what you tell them: add one (by its form, a signed-in folder or
/// signing in), remove, rename, move, sign in again (TARGET §2.1).
///
/// It owns the logins and knows no one above it. What its provider must
/// follow — a login kept or let go — it reports through `onChange`, the one
/// closure the provider gives it: an event going out, never a reference up.
@MainActor
@Observable
public final class Accounts {
    /// What happened to the logins, for the provider to follow.
    enum Change {
        /// A login was kept; `byKey` when the person supplied its key — an
        /// opt-in to the product too.
        case added(Account, byKey: Bool)
        case removed(Account)
        /// Its account at ay-gateway was found, or is gone from there.
        case linked(Account)
    }

    /// The logins, in the person's order — never empty, one the default.
    private(set) var logins: [Account] = []
    /// Nobody signed in to the vendor's CLI on this Mac, read when ay-gateway
    /// brought accounts of its own.
    private var plainIsUnused = false

    /// The logins to show: every one, without a plain login nobody signed in
    /// to while ay-gateway's accounts are there.
    private var shown: [Account] {
        plainIsUnused && logins.contains { $0.madeBy == .gateway } ? logins.filter { !$0.isDefault } : logins
    }

    @ObservationIgnored private let definition: ProviderDefinition
    @ObservationIgnored private let settings: any MultiAccountSettingsRepository
    @ObservationIgnored private let configuration: Configuration
    @ObservationIgnored private let folders: any LoginFolders
    @ObservationIgnored private let makeDataSource: (DataSourceDefinition, String) -> DataSource
    @ObservationIgnored private let makeUsageHistory: ((UsageLog.Definition, String) -> UsageHistory?)?
    /// Where what happened goes — given once by the provider.
    @ObservationIgnored private var onChange: (Change) -> Void = { _ in }

    init(definition: ProviderDefinition, settings: any MultiAccountSettingsRepository, configuration: Configuration,
         folders: any LoginFolders, makeDataSource: @escaping (DataSourceDefinition, String) -> DataSource,
         makeUsageHistory: ((UsageLog.Definition, String) -> UsageHistory?)?) {
        self.definition = definition
        self.settings = settings
        self.configuration = configuration
        self.folders = folders
        self.makeDataSource = makeDataSource
        self.makeUsageHistory = makeUsageHistory
    }

    /// The logins saved for this provider, made — the plain login first
    /// (with the history and guest passes only it has), then each saved one,
    /// in the saved order.
    func start(plainHistory: UsageHistory?, guestPasses: GuestPasses?,
               onChange: @escaping (Change) -> Void, saved: [ProviderAccountConfig]) {
        let label = settings.defaultAccountLabel(forProvider: id) ?? ""
        logins = [Account(definition: definition, settings: settings, login: ProviderAccount(providerId: id, label: label),
                          values: [:], usageHistory: plainHistory, guestPasses: guestPasses)]
        for config in saved { attach(config) }
        readGatewayLink(of: plain)
        if saved.contains(where: { $0.madeBy == .gateway }) { plainIsUnused = isPlainUnused }
        let order = settings.accountOrder(forProvider: id)
        logins = logins.enumerated().sorted { lhs, rhs in
            let (left, right) = (order.firstIndex(of: lhs.element.accountId) ?? order.count + lhs.offset,
                                 order.firstIndex(of: rhs.element.accountId) ?? order.count + rhs.offset)
            return left < right
        }.map(\.element)
        self.onChange = onChange
    }

    private var id: String { definition.id }
    private var name: String { definition.profile.name }

    // MARK: - It answers

    /// The plain login the CLI already uses — found by being the default,
    /// wherever the person moved it.
    public var plain: Account { logins.first(where: \.isDefault)! }

    /// The login a person or a link names: its id, its account id
    /// (`default` for the plain login), its name or its email — any case.
    public func named(_ name: String) -> Account? {
        let wanted = name.lowercased()
        return logins.first { $0.id.lowercased() == wanted || $0.accountId.lowercased() == wanted }
            ?? logins.first { $0.displayName.lowercased() == wanted || $0.accountEmail?.lowercased() == wanted }
    }

    /// The logins that count, neither paused nor turned off in ay-gateway —
    /// the one filter the product, the lineup and every judgement read
    /// (CANONICAL §5). The others are out of all of them.
    public var unpaused: [Account] { shown.filter(\.isCounted) }

    /// The paused and the turned-off logins: on the product's page, out of
    /// every judgement.
    public var paused: [Account] { shown.filter { !$0.isCounted } }

    /// More than one unpaused login, so each needs telling apart by name.
    public var hasSeveral: Bool {
        unpaused.prefix(2).count > 1
    }

    /// The unpaused login with the most left — *switch to work*.
    public var best: Account? {
        unpaused.max {
            ($0.snapshot?.lowestQuota?.percentRemaining ?? -.infinity) < ($1.snapshot?.lowestQuota?.percentRemaining ?? -.infinity)
        }
    }

    /// A product's logins are interchangeable (CANONICAL §5): it is as
    /// healthy as its healthiest unpaused login, so one empty login never holds
    /// it at DEPLETED while another has room. A login with no usage yet never
    /// stands for it.
    public var status: QuotaStatus {
        unpaused.filter { $0.snapshot != nil }.map(\.status).min() ?? .healthy
    }

    /// What *Add Account*'s form asks for: the account settings the active
    /// data source uses.
    public var form: [Setting] {
        definition.accountSettings.filter { $0.isUsed(by: configuration.activeKind) }
    }

    // MARK: - Tell it

    /// A saved login kept beside the default one — what each way of adding
    /// ends in. `nil` when the definition has no added accounts, the login is
    /// already listed, or its values don't fill what the definition needs.
    @discardableResult
    func add(_ config: ProviderAccountConfig, byKey: Bool = false) -> Account? {
        guard let account = attach(config) else { return nil }
        settings.addAccount(config, forProvider: id)
        onChange(.added(account, byKey: byKey))
        return account
    }

    /// *Choose Signed-in Folder* — adds the login a folder holds, read by the
    /// definition's own lookups filled with that folder. Refused when the
    /// folder holds no key, or the login is the default one or already listed.
    @discardableResult
    public func add(signedInAt folder: URL) throws -> Account {
        try add(SignedInFolder(url: folder, madeBy: .folder))
    }

    /// *Add Account* by its form — the login's own account-scope settings.
    /// Each value keeps its setting's rule, a default fills a blank, a path
    /// is never another login's, and a secret is kept in the vault under the
    /// new login's id — read back before the login is kept, so nothing is
    /// half saved. Supplying a key opts the login, and its product, in.
    @discardableResult
    public func add(filling entered: [String: String]) throws -> Account {
        let form = form
        guard !form.isEmpty else { throw UsageError.executionFailed("\(name) has no account form.") }
        var entry = SettingEntry()
        for setting in form {
            let value = setting.value(from: entered[setting.id])
            if let problem = setting.check(value, paths: configuration.paths) { throw UsageError.executionFailed(problem) }
            if isTaken(value, by: setting) {
                throw UsageError.executionFailed("Choose a separate folder for \(setting.label) — another \(name) login uses this one.")
            }
            setting.keep(value, in: &entry, paths: configuration.paths)
        }
        guard entry.secrets.isEmpty || configuration.vault != nil else {
            throw UsageError.executionFailed("ay-bar can't keep this key securely here.")
        }
        let config = ProviderAccountConfig(accountId: UUID().uuidString.lowercased(), label: "", probeConfig: entry.values, madeBy: .form)
        let lineupId = config.toProviderAccount(providerId: id).id
        do {
            try configuration.keep(entry.secrets, for: lineupId)
        } catch {
            throw UsageError.executionFailed("ay-bar couldn't keep this key securely. The account wasn't added.")
        }
        guard let account = add(config, byKey: true) else {
            for name in entry.secrets.keys { configuration.vault?.delete(name, provider: lineupId) }
            throw UsageError.executionFailed("This \(name) account can't be added.")
        }
        account.isPaused = false
        return account
    }

    /// *Sign in with browser* — runs the definition's login into a new folder
    /// under `root`, then adds it as *Choose Signed-in Folder* would. A folder
    /// that ends up holding no new login is deleted.
    @discardableResult
    public func signIn(with runner: AccountSignIn = AccountSignIn(), under root: URL = SignedInFolder.signInRoot) async throws -> Account {
        let folder = SignedInFolder.forSignIn(to: id, under: root)
        guard let call = try configuration.running.signInCall(into: folder.url.path) else {
            throw UsageError.executionFailed("\(name) has no sign-in.")
        }
        try await runner.signIn(call, into: folder.url)
        do {
            return try add(folder)
        } catch {
            folders.delete(folder.url)
            throw error
        }
    }

    /// *Re-auth* for a login ay-bar signed in to: runs the definition's
    /// login again in that login's own folder. Refresh it after, so the
    /// identity rule decides whether the same person came back. A folder the
    /// person chose is theirs to sign in to; ay-bar never runs a login there.
    public func signInAgain(_ account: Account, with runner: AccountSignIn = AccountSignIn()) async throws {
        guard let folder = account.folder, folder.goesWithAccount, let call = try configuration.running.signInCall(into: folder.url.path) else {
            throw UsageError.executionFailed("Sign in again in this folder yourself, then refresh.")
        }
        try await runner.signInAgain(call, in: folder.url)
    }

    /// *Remove* — forgets the login here and its saved settings, and deletes
    /// the folder only when ay-bar made it by signing in. A folder the
    /// person chose is theirs and stays. The default login can't be removed.
    public func remove(_ account: Account) {
        guard !account.isDefault, logins.contains(where: { $0 === account }) else { return }
        if let folder = account.folder, folder.goesWithAccount {
            folders.delete(folder.url)
        }
        // Whatever of the form went to the vault goes with the login.
        for setting in definition.accountSettings {
            configuration.vault?.delete(setting.id, provider: account.id)
        }
        if let auth = account.values[ProviderDefinition.Accounts.gatewayAuthValue], canReadGateway {
            removedAtGateway.insert(GatewayLogin.fileName(auth))
        }
        forget(account)
    }

    private func forget(_ account: Account) {
        logins.removeAll { $0 === account }
        account.usageHistory = nil
        settings.removeAccount(accountId: account.accountId, forProvider: id)
        onChange(.removed(account))
    }

    /// *Rename* — the name the person gives a login. Who it is, its values
    /// and its usage stay; an empty name goes back to the email.
    public func rename(_ account: Account, to name: String) {
        guard logins.contains(where: { $0 === account }) else { return }
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if account.isDefault {
            settings.setDefaultAccountLabel(label.isEmpty ? nil : label, forProvider: id)
        } else if let saved = settings.accounts(forProvider: id).first(where: { $0.accountId == account.accountId }) {
            settings.updateAccount(saved.named(label), forProvider: id)
        }
        account.label = label
    }

    /// *Move* — puts a login at `index` in the person's order, saved.
    public func move(_ account: Account, to index: Int) {
        var moved = shown
        guard let from = moved.firstIndex(where: { $0 === account }) else { return }
        moved.remove(at: from)
        moved.insert(account, at: Swift.min(Swift.max(0, index), moved.count))
        logins = moved + logins.filter { login in !moved.contains { $0 === login } }
        settings.setAccountOrder(logins.map(\.accountId), forProvider: id)
    }

    // MARK: - Private

    /// A saved login made — its values checked against what the definition
    /// needs, its own usage history handed to it.
    @discardableResult
    private func attach(_ config: ProviderAccountConfig) -> Account? {
        let login = config.toProviderAccount(providerId: id)
        guard definition.accounts != nil, !login.isDefault, !logins.contains(where: { $0.id == login.id }) else {
            return nil
        }
        var values = config.probeConfig
        let folder = ProviderDefinition.Accounts.folderValue
        if definition.accounts?.folder != nil, let value = values[folder], !value.isEmpty {
            values[folder] = configuration.paths.canonical(value)
        }
        for setting in definition.accountSettings {
            if case .path = setting.kind, let value = values[setting.id], !value.isEmpty {
                values[setting.id] = configuration.paths.canonical(value)
            }
        }
        do {
            _ = try configuration.sources(for: values, isDefault: false)
        } catch {
            AppLog.providers.error("\(self.id): can't run account \(login.id): \(error.localizedDescription)")
            return nil
        }
        let history = definition.usageHistory(forAccount: values).flatMap { own in makeUsageHistory?(own, login.id) }
        let account = Account(definition: definition, settings: settings, login: login, values: values,
                              madeBy: config.madeBy, usageHistory: history)
        account.gatewayName = values[Self.gatewayName]
        account.isLinkedToGateway = config.madeBy != .gateway && Self.isFound(values)
        logins.append(account)
        return account
    }

    /// Two logins never share a path setting — the default login's included.
    private func isTaken(_ value: String, by setting: Setting) -> Bool {
        logins.contains { account in
            guard let other = configuration.value(of: setting, ownValues: account.isDefault ? [:] : account.values) else { return false }
            return setting.isSamePlace(value, as: other, paths: configuration.paths)
        }
    }

    private func add(_ folder: SignedInFolder) throws -> Account {
        guard let rule = definition.accounts?.folder else {
            throw UsageError.executionFailed("\(name) has no added accounts.")
        }
        let home = folder.url.resolvingSymlinksInPath().path
        let defaultHome = rule.default.map { URL(fileURLWithPath: DataSources.expandPath($0)).resolvingSymlinksInPath().path }
        guard home != defaultHome else {
            throw UsageError.executionFailed("This is the default \(name) login, which is already listed.")
        }
        let values = [ProviderDefinition.Accounts.folderValue: home]
        guard let login = signedIn(to: home, rule: rule), let accountId = login.accountId, let email = login.email else {
            throw UsageError.executionFailed(rule.notSignedIn ?? "No \(name) login found in this folder.")
        }
        let listed = logins.contains {
            $0.values[ProviderDefinition.Accounts.accountIdValue] == accountId || $0.folder?.url.resolvingSymlinksInPath().path == home
        }
        guard accountId != plainAccountId(rule: rule), !listed else {
            throw UsageError.executionFailed("This \(name) account is already listed.")
        }
        let config = ProviderAccountConfig(
            accountId: UUID().uuidString.lowercased(), label: "", email: email,
            probeConfig: values.merging([ProviderDefinition.Accounts.accountIdValue: accountId]) { _, id in id },
            madeBy: folder.madeBy
        )
        guard let account = add(config) else {
            throw UsageError.executionFailed("This \(name) login can't be added.")
        }
        return account
    }

    /// Who the plain login is, read the way an added folder's login is.
    private func plainAccountId(rule: ProviderDefinition.Accounts.Folder) -> String? {
        let sources = (try? configuration.sources(for: [:], isDefault: true)) ?? []
        return sources.lazy.map { self.makeDataSource($0, self.id) }.compactMap { $0.value(of: rule.signedInAs.id) }.first
    }

    /// Who is signed in with these values — *Signed in as …*, read through
    /// the first data source that looks up a key. A folder whose key does not
    /// answer holds no login, whatever else it holds.
    private func signedIn(to folder: String, rule: ProviderDefinition.Accounts.Folder) -> (accountId: String?, email: String?)? {
        guard let source = try? configuration.running.dataSources(findingWhoIsSignedInTo: folder)
            .first(where: { $0.credential != nil }) else { return nil }
        let live = makeDataSource(source, "\(id).new")
        guard live.hasKey else { return nil }
        return (live.value(of: rule.signedInAs.id).flatMap { $0.isEmpty ? nil : $0 }, live.value(of: rule.signedInAs.email))
    }
}

// MARK: - The accounts ay-gateway holds

extension Accounts {
    /// Before a read: a login signed in as somebody else since it was linked is
    /// on its own again, so it never shows another person's numbers.
    func dropOutdatedLink(of login: Account) {
        guard login.isLinkedToGateway else { return }
        let person = whoIsSignedIn(to: login)
        let saved = savedPerson(of: login)
        guard saved == nil || saved != person?.fingerprint else { return }
        dropOtherNames(of: login, unless: person)
        _ = link(login, to: nil, as: nil)
    }
}

public extension Accounts {
    /// Whether this provider can read an account at ay-gateway.
    var canReadGateway: Bool { definition.dataSource(ProviderDefinition.Accounts.gatewayDataSource) != nil }

    /// Whether a login's limits are asked of ay-gateway first.
    func readsAtGateway(_ login: Account) -> Bool {
        login.madeBy == .gateway || (login.isLinkedToGateway && (definition.sharesGateway || !configuration.isPicked))
            || configuration.activeKind == ProviderDefinition.Accounts.gatewayDataSource
    }

    /// The gateway's file for the account a login is read as there; `nil` when
    /// it isn't read there.
    func gatewayFile(of login: Account) -> String? {
        readsAtGateway(login) ? gatewayAccount(of: login).map(GatewayLogin.fileName) : nil
    }

    /// Whether any login came from ay-gateway without being set up here.
    var hasFoundAtGateway: Bool { logins.contains { $0.madeBy == .gateway || $0.isLinkedToGateway } }

    /// The accounts the person removed here show up again when ay-gateway
    /// still holds them.
    func welcomeBackRemoved() { removedAtGateway = [] }

    /// Follows the accounts ay-gateway holds: `held` is all of them. One
    /// already set up here by hand stays as it is. One a login here is signed
    /// in to is read through the gateway in that login's place. Every other
    /// one is an account of its own, and goes when the gateway lets it go; its
    /// kept usage stays. Being turned off there changes none of that: the
    /// account says so where it is. Answers whether anything changed.
    @discardableResult
    func follow(_ held: [GatewayLogin]) -> Bool {
        guard canReadGateway else { return false }
        let gatewayAuth = ProviderDefinition.Accounts.gatewayAuthValue
        var changed = false
        let byHand = Set(logins.compactMap { login -> String? in
            guard login.madeBy != .gateway, !login.isLinkedToGateway else { return nil }
            return (login.isDefault ? settings.value(gatewayAuth, forProvider: id) : login.values[gatewayAuth]).map(GatewayLogin.fileName)
        })
        let removed = removedAtGateway.intersection(held.map(\.file))
        if removed != removedAtGateway { removedAtGateway = removed }
        var rest = held.filter { !byHand.contains($0.file) }

        for login in logins where login.madeBy != .gateway {
            guard login.isLinkedToGateway || gatewayAccount(of: login) == nil else { continue }
            let person = whoIsSignedIn(to: login)
            dropOtherNames(of: login, unless: person)
            let same = rest.filter { held in person.map(held.isSame) ?? false }
            let match = same.first { !$0.isOff } ?? same.first
            rest.removeAll { $0 == match }
            // one that is read on its own has numbers, and the gateway has none
            // of an account that is off
            guard match?.isOff != true || login.isLinkedToGateway else { continue }
            if link(login, to: match, as: person) { changed = true }
        }

        rest.removeAll { removed.contains($0.file) }
        for login in logins where login.madeBy == .gateway {
            guard !rest.contains(where: { $0.accountId == login.accountId }) else { continue }
            // the other gateways it is used through were set by hand
            let others = login.values.filter { OtherGateway.allKeys.contains($0.key) }
            if !others.isEmpty { settings.setValue(Self.text(others), Self.kept(login.accountId), forProvider: id) }
            forget(login)
            changed = true
        }
        for found in rest {
            var values = [gatewayAuth: found.file]
            values[Self.gatewayName] = found.name
            let known = logins.first(where: { $0.accountId == found.accountId })
            let others = known?.values.filter { OtherGateway.allKeys.contains($0.key) }
                ?? Self.values(settings.value(Self.kept(found.accountId), forProvider: id))
            values.merge(others) { own, _ in own }
            if let known {
                guard known.values != values else { continue }
                keep(values, of: known)
                known.gatewayName = found.name
                changed = true
            } else if add(ProviderAccountConfig(accountId: found.accountId, label: "", email: found.email,
                                                probeConfig: values, madeBy: .gateway)) != nil {
                if !others.isEmpty { settings.setValue(nil, Self.kept(found.accountId), forProvider: id) }
                changed = true
            }
        }

        let off = Set(held.filter(\.isOff).map(\.file))
        for login in logins {
            let isOff = gatewayFile(of: login).map(off.contains) ?? false
            guard isOff != login.isTurnedOff else { continue }
            if isOff { login.turnOff() } else { login.turnedOffSince = nil }
            changed = true
        }

        let unused = logins.contains { $0.madeBy == .gateway } && isPlainUnused
        if unused != plainIsUnused {
            plainIsUnused = unused
            changed = true
        }
        return changed
    }
}

public extension Accounts {
    /// The gateways a login is used through beside its page's.
    func otherGateways(of login: Account) -> [OtherGateway] {
        OtherGateway.read { login.isDefault ? settings.value($0, forProvider: id) : login.values[$0] }
    }

    /// Asks these for the login's usage too, from now on.
    func setOtherGateways(_ gateways: [OtherGateway], of login: Account) {
        let values = OtherGateway.values(gateways)
        guard OtherGateway.read({ values[$0] ?? nil }) != otherGateways(of: login) else { return }
        save(values, of: login)
        remakeHistory(of: login)
    }
}

private extension Accounts {
    func save(_ values: [String: String?], of login: Account) {
        if login.isDefault {
            for (key, value) in values { settings.setValue(value, key, forProvider: id) }
        } else {
            keep(values.reduce(into: login.values) { $0[$1.key] = $1.value }, of: login)
        }
    }

    func remakeHistory(of login: Account) {
        let history = login.isDefault ? definition.usageHistory(forDefaultAccount: configuration.defaultAccountValues)
                                      : definition.usageHistory(forAccount: login.values)
        login.usageHistory = history.flatMap { makeUsageHistory?($0, login.id) }
    }

    func savedPerson(of login: Account) -> String? {
        login.isDefault ? settings.value(Self.gatewayPerson, forProvider: id) : login.values[Self.gatewayPerson]
    }

    /// Somebody else signed in to this login. The account names written for
    /// the other gateways are the person's before, so they go.
    func dropOtherNames(of login: Account, unless person: GatewayLogin.Person?) {
        guard let saved = savedPerson(of: login), let person, saved != person.fingerprint else { return }
        let others = otherGateways(of: login)
        guard others.contains(where: { !$0.account.isEmpty }) else { return }
        save(OtherGateway.values(others.map { OtherGateway(address: $0.address, keyFile: $0.keyFile) }), of: login)
        remakeHistory(of: login)
    }

    /// Where the other gateways of an account wait while the gateway it was
    /// found at doesn't hold it.
    static func kept(_ accountId: String) -> String { "gatewaysOf-\(accountId)" }

    static func text(_ values: [String: String]) -> String? {
        (try? JSONEncoder().encode(values)).map { String(decoding: $0, as: UTF8.self) }
    }

    static func values(_ text: String?) -> [String: String] {
        text.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) } ?? [:]
    }

    static var gatewayName: String { "gatewayName" }
    /// Holds the same value as `gatewayAuth` while ay-bar set that itself, so
    /// a value the person writes over it is theirs.
    static var gatewayFound: String { "gatewayAuthFound" }
    static var gatewayRemoved: String { "gatewayRemoved" }
    /// Who the login was signed in as when ay-bar set that, hashed.
    static var gatewayPerson: String { "gatewayPerson" }

    static func isFound(_ values: [String: String]) -> Bool {
        values[gatewayFound] != nil && values[gatewayFound] == values[ProviderDefinition.Accounts.gatewayAuthValue]
    }

    /// The gateway accounts the person removed here, by file name.
    var removedAtGateway: Set<String> {
        get { Set((settings.value(Self.gatewayRemoved, forProvider: id) ?? "").split(separator: "\n").map(String.init)) }
        set { settings.setValue(newValue.isEmpty ? nil : newValue.sorted().joined(separator: "\n"), Self.gatewayRemoved, forProvider: id) }
    }

    /// The gateway account a login reads, saved for it.
    func gatewayAccount(of login: Account) -> String? {
        let key = ProviderDefinition.Accounts.gatewayAuthValue
        let value = login.isDefault ? settings.value(key, forProvider: id) : login.values[key]
        return value.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
    }

    /// Reads what an earlier launch linked the plain login to.
    func readGatewayLink(of login: Account) {
        let keys = [ProviderDefinition.Accounts.gatewayAuthValue, Self.gatewayFound, Self.gatewayName]
        let values = keys.reduce(into: [String: String]()) { $0[$1] = settings.value($1, forProvider: id) }
        login.isLinkedToGateway = Self.isFound(values)
        login.gatewayName = login.isLinkedToGateway ? values[Self.gatewayName] : nil
    }

    /// Reads `login` at `held` from now on, or on its own again with `nil`.
    func link(_ login: Account, to held: GatewayLogin?, as person: GatewayLogin.Person?) -> Bool {
        let now = login.isLinkedToGateway ? gatewayAccount(of: login) : nil
        guard now != held?.file || login.gatewayName != held?.name else { return false }
        // who the names at other gateways are of is known on, also without a link
        let known = otherGateways(of: login).contains { !$0.account.isEmpty } ? savedPerson(of: login) : nil
        let new = [ProviderDefinition.Accounts.gatewayAuthValue: held?.file, Self.gatewayFound: held?.file,
                   Self.gatewayName: held?.name, Self.gatewayPerson: held == nil ? known : person?.fingerprint]
        save(new, of: login)
        login.isLinkedToGateway = held != nil
        login.gatewayName = held?.name
        guard now != held?.file else { return true }
        configuration.remake()
        remakeHistory(of: login)
        // the account it was read as may be somebody else's: its numbers go with it
        if now != nil || (definition.sharesGateway && readsAtGateway(login)) {
            login.snapshot = nil
            login.answeredBy = nil
        }
        login.linkChanges += 1
        login.turnedOffSince = nil
        login.lastError = nil
        login.failuresInARow = 0
        onChange(.linked(login))
        return true
    }

    /// A login's values, saved and in use.
    func keep(_ values: [String: String], of login: Account) {
        if let saved = settings.accounts(forProvider: id).first(where: { $0.accountId == login.accountId }) {
            settings.updateAccount(saved.with(values), forProvider: id)
        }
        login.values = values
    }

    /// Nobody signed in to the plain login, and nothing about it was set by hand.
    var isPlainUnused: Bool {
        guard !configuration.isPicked, gatewayAccount(of: plain) == nil else { return false }
        // nobody can tell whose numbers it has, and the gateway has each account's own
        if definition.accounts?.folder == nil { return true }
        return (plain.snapshot == nil || plain.showsKeptNumbers) && whoIsSignedIn(to: plain) == nil
    }

    /// Who a login's own files say is signed in. Asked of a data source that
    /// looks up no key, so no keychain is read.
    func whoIsSignedIn(to login: Account) -> GatewayLogin.Person? {
        guard let rule = definition.accounts?.folder,
              let source = try? configuration.sources(for: login.values, isDefault: login.isDefault).first(where: { !$0.companion && $0.credential == nil })
        else { return nil }
        let live = makeDataSource(source, login.id)
        func field(_ name: String) -> String? {
            guard rule.signedInAs.fields[name] != nil, let field = try? IdentityField(path: "$signedInAs.\(name)"),
                  let value = live.value(of: field), !value.isEmpty else { return nil }
            return value
        }
        guard let email = field("email") else { return nil }
        return GatewayLogin.Person(email: email, ids: [field("organizationId"), field("accountId")].compactMap(\.self))
    }
}

/// An account ay-gateway holds, as its account list names it.
public struct GatewayLogin: Sendable, Hashable {
    /// The gateway's file for it, which names it when its limits are asked for.
    public let file: String
    /// What the person called it on the gateway, when they did.
    public let name: String?
    public let email: String?
    /// Turned off there: the gateway keeps its sign-in and doesn't use it.
    public let isOff: Bool

    public init(file: String, name: String? = nil, email: String? = nil, isOff: Bool = false) {
        self.file = Self.fileName(file)
        self.name = name
        self.email = email
        self.isOff = isOff
    }

    /// The gateway takes a file's path or its name for the same account.
    static func fileName(_ path: String) -> String {
        String(path.trimmingCharacters(in: .whitespaces).split(separator: "/").last ?? "")
    }

    /// Its id here: the same each time it is found, so what is kept under it
    /// is found again, and without the email its file name holds.
    var accountId: String { "gateway-" + sha256Hex(file).prefix(12) }

    /// Who a login on this Mac is signed in as.
    struct Person: Equatable {
        let email: String
        /// The organization and the account, as the vendor numbers them.
        let ids: [String]
        var fingerprint: String { String(sha256Hex(([email.lowercased()] + ids).joined(separator: "\n")).prefix(16)) }
    }

    /// The same email in the same organization. The gateway writes the first 8
    /// characters of the organization's hash into the file name; a file or a
    /// login without one is told apart by its email alone.
    func isSame(as person: Person) -> Bool {
        guard let email, email.lowercased() == person.email.lowercased() else { return false }
        let parts = file.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[1].count == 8, parts[1].allSatisfy(\.isHexDigit), !person.ids.isEmpty else { return true }
        return person.ids.contains { sha256Hex($0).hasPrefix(parts[1].lowercased()) }
    }
}

// MARK: - Its logins, as a collection

extension Accounts: @MainActor RandomAccessCollection {
    public var startIndex: Int { shown.startIndex }
    public var endIndex: Int { shown.endIndex }
    public subscript(position: Int) -> Account { shown[position] }
}
