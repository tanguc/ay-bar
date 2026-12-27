import SwiftUI
import Domain
import Infrastructure

/// The Settings window: the sidebar, the search and the chosen pane. The
/// title bar is hidden, so the traffic lights sit on the sidebar's top.
struct SettingsWindowView: View {
    let monitor: QuotaMonitor

    /// The one object allowed to write to the linked device. The iPhone cards
    /// send through it rather than opening a second publishing path of their
    /// own, so a button press and the background publish cannot both start a tile.
    let notifyDriver: NotifyPublishDriver

    var onHookSettingsChanged: ((Bool) -> Void)?

    /// The Local API switch's start and stop, run by the app even while other
    /// windows are closed (the same path the hooks switch takes).
    var onLocalAPISettingsChanged: ((Bool) -> Void)?

    @Environment(\.appTheme) private var theme
    @State private var selection: SettingsSection
    @State private var searchText: String
    @State private var target: SettingsItem?
    @State private var provider: String?
    /// The Providers pane opens with its new account card
    @State private var addsAccount = false
    /// Grows with each such request, so an open pane starts over with the card
    @State private var addAccountRequests = 0
    @State private var marked: SettingsSearchResult?
    @FocusState private var isSearching: Bool
    #if ENABLE_SPARKLE
    @Environment(\.sparkleUpdater) private var sparkleUpdater
    #endif

    init(monitor: QuotaMonitor, notifyDriver: NotifyPublishDriver, section: SettingsSection = .general, search: String = "",
         provider: String? = nil, onHookSettingsChanged: ((Bool) -> Void)? = nil, onLocalAPISettingsChanged: ((Bool) -> Void)? = nil) {
        self.monitor = monitor
        self.notifyDriver = notifyDriver
        self.onHookSettingsChanged = onHookSettingsChanged
        self.onLocalAPISettingsChanged = onLocalAPISettingsChanged
        _selection = State(initialValue: section)
        _searchText = State(initialValue: search)
        _provider = State(initialValue: provider)
    }

    private var results: [SettingsSearchResult] {
        let tabs = monitor.productTabs
        return SettingsSearchResult.matching(searchText, providers: tabs.map { ($0.id, $0.name) }, isShown: { item in
            if item.section == .providers { return tabs.contains { ProviderOffers.has(item, $0) } }
            return SettingsWindowView.isShown(item)
        })
    }

    /// Whether this Mac and this build have the setting at all.
    static func isShown(_ item: SettingsItem) -> Bool {
        switch item {
        case .updateChannel, .checkAutomatically, .installAutomatically:
            #if ENABLE_SPARKLE
            return true
            #else
            return false
            #endif
        case .notch, .notchWhenIdle: return MacHardware.offersNotch(.shared)
        case .touchBar: return MacHardware.hasTouchBar
        default: return true
        }
    }

    private var isShowingResults: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let results = results
        HStack(spacing: 0) {
            SettingsSidebarView(monitor: monitor, selection: sidebarSelection,
                                visible: isShowingResults ? Set(results.map(\.section)) : nil)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    SettingsSearchField(text: $searchText, isFocused: $isSearching,
                                        move: { move($0, in: results) }, submit: { openMarked(in: results) })
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 0)

                Group {
                    if isShowingResults {
                        SettingsSearchResults(query: searchText.trimmingCharacters(in: .whitespaces), results: results,
                                              marked: marked ?? results.first, open: open)
                    } else {
                        activePane
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .background { background.ignoresSafeArea() }
        .environment(\.settingsTarget, target)
        .onChange(of: searchText) { marked = nil }
        .onAppear { followRoute() }
        .onChange(of: SettingsRoute.shared.requested) { followRoute() }
        .frame(minWidth: 800, minHeight: AySize.settingsMinHeight)
        .background {
            // ⌘F goes to the search, as in any window with one
            Button("Search settings") { isSearching = true }
                .keyboardShortcut("f")
                .hidden()
                .accessibilityHidden(true)
        }
        .background(TouchBarWindowAccessor())
        .touchBar {
            AyBarNativeTouchBar(monitor: monitor)
        }
        // The hooks switch posts this from its pane; the app's start and stop
        // must run even while the menu bar popover is closed.
        .onReceive(NotificationCenter.default.publisher(for: .hookSettingsChanged)) { notification in
            let enabled = notification.userInfo?["enabled"] as? Bool ?? false
            onHookSettingsChanged?(enabled)
        }
        .onReceive(NotificationCenter.default.publisher(for: .localAPISettingsChanged)) { notification in
            let enabled = notification.userInfo?["enabled"] as? Bool ?? false
            onLocalAPISettingsChanged?(enabled)
        }
    }

    /// Picking a pane ends a search and forgets what an earlier one marked.
    private var sidebarSelection: Binding<SettingsSection?> {
        Binding(get: { isShowingResults ? nil : selection }, set: { section in
            guard let section else { return }
            searchText = ""
            target = nil
            addsAccount = false
            selection = section
        })
    }

    private func move(_ step: Int, in results: [SettingsSearchResult]) {
        guard !results.isEmpty else { return }
        let current = marked.flatMap(results.firstIndex(of:)) ?? 0
        marked = results[min(max(current + step, 0), results.count - 1)]
    }

    private func openMarked(in results: [SettingsSearchResult]) {
        guard let result = marked ?? results.first else { return }
        open(result)
    }

    private func open(_ result: SettingsSearchResult) {
        searchText = ""
        addsAccount = false
        selection = result.section
        switch result {
        case .setting(let item): target = item.hiddenBy(.shared, isPhoneLinked: isPhoneLinked, checksForUpdates: checksForUpdates) ?? item
        case .provider(let id, _):
            target = nil
            provider = id
        }
    }

    private var isPhoneLinked: Bool {
        let link = AppSettings.shared.notify
        return !link.notifyDeviceId().isEmpty && link.hasNotifyDeviceToken()
    }

    private var checksForUpdates: Bool {
        #if ENABLE_SPARKLE
        sparkleUpdater?.automaticallyChecksForUpdates ?? true
        #else
        true
        #endif
    }

    /// Opens on the pane asked for from outside, when there is one.
    private func followRoute() {
        guard let section = SettingsRoute.shared.take() else { return }
        searchText = ""
        target = nil
        if let asked = SettingsRoute.shared.takeProvider() { provider = asked }
        addsAccount = SettingsRoute.shared.takeAddsAccount()
        if addsAccount { addAccountRequests += 1 }
        selection = section
        // after the pane, so one that was scrolled away from it goes back
        if let item = SettingsRoute.shared.takeItem() { Task { target = item } }
    }

    @ViewBuilder
    private var activePane: some View {
        switch selection {
        case .general: GeneralPane()
        case .appearance: AppearancePane()
        case .menuBar: MenuBarPane(monitor: monitor)
        case .providers: ProvidersPane(monitor: monitor, selection: $provider, addingAccount: addsAccount).id(addAccountRequests)
        case .notify: NotifyPane()
        case .syncAlerts: SyncAlertsPane(monitor: monitor, notifyDriver: notifyDriver)
        case .hooks: HooksPane()
        case .localAPI: LocalAPIPane()
        case .gateway: GatewayPane()
        case .logs: LogsPane()
        case .updates: UpdatesPane()
        case .about: AboutPane(monitor: monitor)
        }
    }

    @ViewBuilder
    private var background: some View {
        ZStack {
            Rectangle().fill(theme.backgroundGradient)
        }
    }
}
