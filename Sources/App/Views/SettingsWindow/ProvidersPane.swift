import AppKit
import SwiftUI
import Domain
import Infrastructure
import Providers

/// Providers: every provider on the left, the chosen one's accounts and
/// settings on the right. Each side scrolls on its own, so a long list never
/// pushes the accounts away.
struct ProvidersPane: View {
    let monitor: QuotaMonitor
    @Binding var selection: String?

    @Environment(\.appTheme) private var theme
    @Environment(\.settingsTarget) private var target
    @State private var settings = AppSettings.shared
    @State private var addingAccount = false
    @State private var addingProvider = false
    @State private var importing: IdentifiedReview?
    @State private var importError: String?
    /// The list's order, taken when it appears: enabled providers first (#141).
    @State private var listOrder: [String] = []
    @FocusState private var focus: AyListFocus?

    init(monitor: QuotaMonitor, selection: Binding<String?>, addingAccount: Bool = false) {
        self.monitor = monitor
        _selection = selection
        _addingAccount = State(initialValue: addingAccount)
    }

    private var chosen: ProductTab? {
        listedProducts.first { $0.id == selection } ?? listedProducts.first
    }

    /// Every product, in the order the list took when it appeared.
    private var listedProducts: [ProductTab] {
        let all = monitor.productTabs
        let order = listOrder.isEmpty ? Self.freshOrder(all) : ProviderListOrder.keeping(listOrder, current: all.map(\.id))
        return order.compactMap { id in all.first { $0.id == id } }
    }

    private static func freshOrder(_ tabs: [ProductTab]) -> [String] {
        ProviderListOrder.listed(tabs.map { ($0.id, $0.isEnabled) })
    }

    private var canAddAccount: Bool {
        chosen.map { ProviderOffers.has(.addAccount, $0) } ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsPaneHeader(title: "Providers", subtitle: "Pick a provider to manage its accounts.") {
                // hidden everywhere is a choice made in General, not undone from here
                if !settings.hideAccountEmail {
                    AyButton(settings.accountEmails == .shown ? "Mask emails" : "Show emails", height: 24) {
                        settings.accountEmails = settings.accountEmails == .shown ? .masked : .shown
                    }
                    .settingsItem(.showEmails)
                }
                AyButton("Add account", kind: .main, height: 24) { addingAccount = true }
                    .disabled(!canAddAccount || addingAccount)
                    .help(canAddAccount ? "Add another account to \(chosen?.name ?? "")"
                                        : "\(chosen?.name ?? "This provider") can't have more accounts here.")
            }
            .padding(.bottom, 16)
            AyDivider()

            HStack(alignment: .top, spacing: 20) {
                list.frame(width: 176)
                if let chosen {
                    ProviderDetail(monitor: monitor, tab: chosen, addingAccount: $addingAccount,
                                   canMoveUp: listedProducts.first?.id != chosen.id,
                                   canMoveDown: listedProducts.last?.id != chosen.id,
                                   move: { move(chosen, by: $0) }, onDeleted: { selection = nil })
                        .id(chosen.id)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 28)
        .padding(.top, 6)
        .onAppear {
            listOrder = Self.freshOrder(monitor.productTabs)
            followTarget()
        }
        .onChange(of: target) { followTarget() }
        .onChange(of: chosen?.id) { addingAccount = false }
        .sheet(isPresented: $addingProvider) {
            AddProviderSheet(monitor: monitor) { addingProvider = false }.themedSheet()
        }
        .sheet(item: $importing) { review in
            ImportProviderSheet(monitor: monitor, review: review.value) { importing = nil }.themedSheet()
        }
    }

    // MARK: - The list

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(listedProducts) { tab in
                        ProviderRow(tab: tab, isSelected: tab.id == chosen?.id, isListFocused: focus == .list) {
                            selection = tab.id
                            focus = .list
                        }
                        .contextMenu {
                            Button(tab.isEnabled ? "Turn off" : "Turn on") { monitor.setProductEnabled(tab, enabled: !tab.isEnabled) }
                            Button("Move up") { move(tab, by: -1) }.disabled(tab.id == listedProducts.first?.id)
                            Button("Move down") { move(tab, by: 1) }.disabled(tab.id == listedProducts.last?.id)
                        }
                        .id(tab.id)
                        .focusable(false)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        AyButton("Add provider", height: 24) { addingProvider = true }
                            .settingsItem(.addProvider)
                        AyButton("Import provider", height: 24, action: chooseImport)
                            .settingsItem(.importProvider)
                        if let importError { SettingsNote(importError, tone: .error) }
                    }
                    .padding(.top, 14)
                    .focused($focus, equals: .button("add"))
                }
                .padding(.vertical, 16)
                .padding(.horizontal, 4)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
            .ayEdgeFade()
            .padding(.horizontal, -4)
            .focusable()
            .focused($focus, equals: .list)
            .focusEffectDisabled()
            .onMoveCommand(perform: step)
            .onAppear { proxy.scrollTo(chosen?.id) }
            .onChange(of: chosen?.id) { _, id in proxy.scrollTo(id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Providers")
    }

    private func step(_ direction: MoveCommandDirection) {
        guard direction == .up || direction == .down,
              let index = listedProducts.firstIndex(where: { $0.id == chosen?.id }) else { return }
        let next = index + (direction == .down ? 1 : -1)
        if listedProducts.indices.contains(next) { selection = listedProducts[next].id }
    }

    /// Persists the order (#141). The popover's tabs, the All page and ⌘1 to
    /// ⌘9 read the same one through the monitor. The list may show it with the
    /// providers that are off at its end, so a move goes past the neighbour the
    /// person sees, however far it is in the stored order.
    private func move(_ tab: ProductTab, by offset: Int) {
        let shown = listedProducts.map(\.id)
        guard let index = shown.firstIndex(of: tab.id), shown.indices.contains(index + offset) else { return }
        let stored = monitor.productTabs.map(\.id)
        guard let from = stored.firstIndex(of: tab.id), let to = stored.firstIndex(of: shown[index + offset]) else { return }
        monitor.providers.move(tab.id, by: to - from)
        var order = shown
        order.swapAt(index, index + offset)
        listOrder = order
    }

    /// A search result can name a setting only some providers have: the pane
    /// opens on one that does.
    private func followTarget() {
        guard let target, target.section == .providers else { return }
        if target == .addAccount, chosen.map({ ProviderOffers.has(target, $0) }) == true { addingAccount = true }
        if let chosen, ProviderOffers.has(target, chosen) { return }
        selection = listedProducts.first { ProviderOffers.has(target, $0) }?.id ?? selection
    }

    /// A shared file is read and reviewed; nothing is saved or run yet.
    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.json]
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                importError = nil
                importing = IdentifiedReview(value: try ProviderCatalog().review(Data(contentsOf: url)))
            } catch {
                importError = "Not an ay-bar provider: \(error.localizedDescription)"
            }
        }
    }
}

/// Which settings a provider's page has.
@MainActor
enum ProviderOffers {
    static func has(_ item: SettingsItem, _ tab: ProductTab) -> Bool {
        let definition = tab.provider.definition
        switch item {
        case .providerList, .providerOrder, .showEmails, .addProvider, .importProvider: return true
        case _ where !tab.isEnabled: return false
        case .addAccount: return !(definition.accounts?.ways ?? []).isEmpty
        case .newSessions: return tab.provider.inUse?.offersChoice == true
        case .cliLocation: return definition.cli != nil
        case .providerForm: return tab.id == "deepseek" || !definition.defaultLoginSettings.isEmpty
        case .apiBudget: return tab.id == "claude"
        case .customProvider: return definition.profile.origin == .custom
        default: return true
        }
    }
}

/// A provider in the list: its name, and its accounts, *Login broken*, *Not
/// set up*, *Turned off* or *Off*.
private struct ProviderRow: View {
    let tab: ProductTab
    let isSelected: Bool
    /// The list takes the arrow keys; its selected row wears the ring
    let isListFocused: Bool
    let action: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(RestWhenEmpty.self) private var restWhenEmpty
    @State private var isHovering = false

    private var text: AccountsCardText { AccountsCardText(provider: tab.provider) }
    private var isBroken: Bool { tab.unpaused.contains(where: text.needsReauth) }

    private var note: String {
        if !tab.isEnabled { return "Off" }
        if isBroken { return "Login broken" }
        if let words = text.neverSignedIn(tab.unpaused) { return words }
        if restWhenEmpty.isResting(tab.provider) { return "Resting" }
        if tab.unpaused.isEmpty, tab.paused.contains(where: \.isTurnedOff) { return GatewayAddAccountWords.turnedOff }
        return "\(tab.logins.count)"
    }

    private var spokenNote: String {
        tab.isEnabled && Int(note) != nil ? (tab.logins.count == 1 ? "1 account" : "\(tab.logins.count) accounts") : note
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(AppSettings.shared.shown(tab.name))
                    .ayFont(13, isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected || tab.isEnabled ? theme.textPrimary : theme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                Text(note)
                    .ayFont(11.5)
                    .foregroundStyle(tab.isEnabled && isBroken ? theme.errorColor : theme.textTertiary)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 7)
                .fill(isSelected ? theme.accentPrimary.opacity(0.18) : (isHovering ? theme.raised : .clear)))
            .contentShape(.rect)
        }
        .ayButtonStyle(radius: 7)
        .ayFocusRing(radius: 7, isFocused: isSelected && isListFocused)
        .onHover { isHovering = $0 }
        .help(tab.name)
        .accessibilityLabel("\(tab.name), \(spokenNote)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The chosen provider: its switch, its accounts, then everything about it.
private struct ProviderDetail: View {
    let monitor: QuotaMonitor
    /// The product: its name and its switch head the page.
    let tab: ProductTab
    @Binding var addingAccount: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let move: (Int) -> Void
    let onDeleted: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.settingsTarget) private var target

    private var product: Provider { tab.provider }

    private var subtitle: String {
        guard tab.isEnabled else { return "Off. Turn it on to see its accounts and settings." }
        let text = DataSourceSectionText(definition: product.configuration.definitionAsRun)
        let source = text.choices.first { $0.kind == product.configuration.activeKind }?.label
        let count = AccountsCardText(provider: product).count
        return source.map { "\(count), read through \($0)" } ?? count
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        header
                        if tab.isEnabled {
                            AccountCards(provider: product, monitor: monitor, adding: $addingAccount)
                        }
                    }
                    if tab.isEnabled {
                        DataSourceSection(provider: product, monitor: monitor)
                        ownCards
                        QuotaVisibilityCard(provider: tab.page, monitor: monitor)
                        moreCard
                    } else {
                        SettingsGroup { orderRow }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 16)
                .padding(.bottom, 28)
                .padding(.horizontal, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ayEdgeFade()
            .padding(.horizontal, -4)
            .onAppear { show(target, with: proxy) }
            .onChange(of: target) { _, target in show(target, with: proxy) }
            .onChange(of: addingAccount) { _, adding in if adding { show(.addAccount, with: proxy) } }
        }
    }

    private func show(_ target: SettingsItem?, with proxy: ScrollViewProxy) {
        guard let target else { return }
        Task { proxy.scrollTo(target, anchor: .center) }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AppSettings.shared.shown(tab.name))
                    .ayFont(15, .semibold)
                    .foregroundStyle(theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .ayFont(12)
                    .foregroundStyle(theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            AySwitch(tab.name, isOn: Binding(get: { tab.isEnabled },
                                             set: { monitor.setProductEnabled(tab, enabled: $0) }))
        }
        .settingsItem(.providerList)
    }

    /// A provider made from a definition has its form; Claude's budget and
    /// DeepSeek's key are still cards of their own.
    @ViewBuilder
    private var ownCards: some View {
        switch product.id {
        case "claude": ClaudeBudgetCard()
        case "deepseek": DeepSeekConfigCard(monitor: monitor)
        default:
            if !product.definition.defaultLoginSettings.isEmpty { ProviderSettingsSection(provider: product) }
        }
    }

    private var moreCard: some View {
        SettingsGroup("More") {
            RestWhenEmptyRow(product: product)
            CustomCardURLField(providerId: tab.page.id)
            orderRow
            if product.definition.profile.origin == .custom {
                CustomProviderCard(provider: product, monitor: monitor, onDeleted: onDeleted)
            }
        }
    }

    private var orderRow: some View {
        SettingsRow(.providerOrder, subtitle: "Its place in this list, in the popover and in the \u{2318}1 to \u{2318}9 shortcuts.") {
            HStack(spacing: 4) {
                AyIconButton(icon: "chevron.up", label: "Move \(tab.name) up") { move(-1) }.disabled(!canMoveUp)
                AyIconButton(icon: "chevron.down", label: "Move \(tab.name) down") { move(1) }.disabled(!canMoveDown)
            }
        }
    }
}

/// While every counted login of the product is out, it is dimmed until a
/// refresh shows room. Its switch is never touched. It renders and tells;
/// `RestWhenEmpty` decides.
private struct RestWhenEmptyRow: View {
    let product: Provider

    @Environment(RestWhenEmpty.self) private var restWhenEmpty

    var body: some View {
        SettingsToggle(.restWhenEmpty, subtitle: "When every account has run out, dim it until a refresh shows room. Its switch stays on.",
                       isOn: Binding(get: { restWhenEmpty.isOn(product) }, set: { restWhenEmpty.turn($0, product: product) }))
    }
}

/// One switch per quota the provider reports (#140), so a person can stop
/// watching the ones they never use. A hidden quota is never shown and never
/// sets a status or an alert, anywhere: the monitor leaves it out of the usage
/// every surface reads.
private struct QuotaVisibilityCard: View {
    let provider: Account
    let monitor: QuotaMonitor

    @State private var refused: String?

    var body: some View {
        SettingsGroup(SettingsItem.watchedQuotas.title, subtitle: "One you turn off disappears everywhere and sets no status and no alert.") {
            if let quotas = provider.snapshot?.quotas, quotas.count > 1 {
                ForEach(quotas, id: \.quotaType) { row($0) }
                if let refused { SettingsNote(refused, tone: .warning).settingsRowPadding() }
            } else {
                SettingsNote("Nothing to choose from yet. The quotas show up here after a refresh that finds more than one.")
                    .settingsRowPadding()
            }
        }
        .settingsItem(.watchedQuotas)
    }

    private func row(_ quota: UsageQuota) -> some View {
        let key = quota.quotaType.quotaKey
        let name = QuotaLabel(quota).name
        return SettingsRow(title: name) {
            AySwitch(name, isOn: Binding(
                get: { !monitor.hiddenQuotaKeys(for: provider).contains(key) },
                set: { watched in
                    refused = monitor.setQuota(key, hidden: !watched, for: provider)
                        ? nil : "Keep at least one quota: \(monitor.lineupLabel(of: provider)) needs something to watch."
                }
            ))
        }
    }
}

/// A review to present as a sheet.
struct IdentifiedReview: Identifiable {
    let id = UUID()
    let value: ImportReview
}
