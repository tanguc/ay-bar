import SwiftUI
import Domain
import Infrastructure
import Providers
#if ENABLE_SPARKLE
import Sparkle
#endif

/// The popover: a header, the tabs or a way back, one page, and a footer.
/// The pages are in `Sources/App/Popover`; this decides which one shows and
/// keeps what the pages share.
struct MenuContentView: View {
    let monitor: QuotaMonitor
    let sessionMonitor: SessionMonitor
    let sessionFocus: SessionFocus
    let notifications: Notifications
    /// The recap's two weeks, read with the All page.
    let recaps: Recaps
    /// Closes the popover (Escape). The presentation binding lives on the App.
    var onClose: (() -> Void)?
    var onHookSettingsChanged: ((Bool) -> Void)?
    /// Off for a picture of the popover, which shows what it was given
    var refreshesOnOpen = true

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(RestWhenEmpty.self) private var restWhenEmpty
    /// The popover's fonts and its width both resolve against this value, so
    /// they can never disagree about how big the popover is.
    @Environment(\.popoverTextSize) private var popoverTextSize
    #if ENABLE_SPARKLE
    @Environment(\.sparkleUpdater) private var sparkleUpdater
    #endif
    @Environment(\.openWindow) private var openWindow

    @State private var settings = AppSettings.shared
    @State var page: PopoverPage = .provider
    @State var view: PopoverView = .quotas
    /// A page over the tabs' own: an account, or claude-mem
    @State var detail: PopoverDetail?
    @State private var showSharePass = false
    /// How many times the popover has opened. The window keeps this view alive
    /// between opens, so folding this into the scroll view's identity starts
    /// every open at the top.
    @State private var openCount = 0
    @State private var hasRequestedNotificationPermission = false
    @State var reach = GatewayReach()

    private var overview: Overview { Overview(monitor, name: monitor.label(of:)) }

    /// All needs two providers; otherwise the provider.
    private var showsAll: Bool { page.shown(allOffered: overview.isOffered, leaderboardOn: false) == .all }

    private var selectedLogin: Account? { monitor.selectedLogin }

    /// The account whose page is open, while it is still there to show
    private var openAccount: (account: Account, tab: ProductTab)? {
        guard case .account(let id) = detail,
              let tab = monitor.tabs.first(where: { $0.contains(id) }),
              let account = tab.logins.first(where: { $0.id == id }) else { return nil }
        return (account, tab)
    }

    /// Nothing on this Mac to read a limit with yet
    private var hasNoAccounts: Bool {
        monitor.tabs.isEmpty || (!monitor.lineup.isEmpty && monitor.lineup.allSatisfy { $0.needsSetup && $0.isDefault && !$0.readsUsage })
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient.ignoresSafeArea()
            if theme.showBackgroundOrbs {
                if theme.id == "christmas" { ChristmasBackgroundOrbs() } else { backgroundOrbs }
            }
            theme.overlayView

            VStack(spacing: 0) {
                header
                content
                footer
                // a theme's floor and its runner's lane
                Color.clear.frame(height: theme.groundHeight + (theme.runner?.laneHeight ?? 0))
            }
            .overlay(alignment: .bottom) {
                if let runner = theme.runner {
                    GroundRunnerView(runner: runner, status: showsAll ? overview.status ?? .healthy : monitor.selectedProviderStatus,
                                     isSyncing: isRefreshing, floorHeight: theme.groundHeight)
                }
            }

            if showSharePass, let guestPass = guestPasses?.pass {
                SharePassOverlay(pass: guestPass) { showSharePass = false }
            }
            if let guestPasses, let passError = guestPasses.error {
                SharePassErrorOverlay(message: passError.localizedDescription) { guestPasses.clearError() }
            }
        }
        .frame(width: popoverTextSize.popoverWidth)
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: AySize.popoverRadius))
        .overlay {
            if let outline = theme.windowOutline {
                RoundedRectangle(cornerRadius: AySize.popoverRadius).strokeBorder(outline, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            if openCount > 0 { detail = nil }
            openCount += 1
            page = settings.popoverOpensOn.page(onOpening: page)
        }
        .background(TouchBarWindowAccessor())
        .background(keyboardShortcuts)
        .background(PopoverKeyWindowAccessor())
        .touchBar { AyBarNativeTouchBar(monitor: monitor) }
        .onReceive(NotificationCenter.default.publisher(for: .hookSettingsChanged)) { notification in
            onHookSettingsChanged?(notification.userInfo?["enabled"] as? Bool ?? false)
        }
        .task {
            guard refreshesOnOpen else { return }
            // Request alert permission once (after app run loop is active)
            if !hasRequestedNotificationPermission {
                hasRequestedNotificationPermission = true
                let granted = await notifications.requestPermission()
                AppLog.notifications.info("Alert permission request result: \(granted ? "granted" : "denied")")
            }

            // Passive: opening the popover is not explicit intent, so Codex in
            // RPC mode must not spawn `codex app-server` here before the session
            // was explicitly verified (issue #216).
            await refresh(kind: .passive)

            #if ENABLE_SPARKLE
            if sparkleUpdater?.automaticallyChecksForUpdates == true {
                sparkleUpdater?.checkForUpdatesInBackground()
            }
            #endif
        }
        .onChange(of: monitor.selectedProviderId) {
            // Another product was picked while the popover is open. Background
            // refresh is the app's own loop.
            if openAccount == nil { detail = nil }
            Task { await refresh() }
        }
        .onChange(of: page) { _, newPage in
            if newPage == .all { Task { await refresh(kind: .passive) } }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if theme.headerStyle == .scoreLine { ScoreLineView(line: scoreLine) }
                HStack(spacing: 10) {
                    Image("AppMark").resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                    HStack(spacing: 4) {
                        Text(settings.popoverTitle.shown)
                            .ayFont(13, .semibold)
                            .lineLimit(1)
                            .foregroundStyle(theme.textPrimary)
                        if theme.id == "christmas" {
                            Image(systemName: "gift.fill").ayFont(11).foregroundStyle(theme.accentPrimary)
                        }
                    }
                    Spacer(minLength: 0)
                    if !hasNoAccounts || view == .models {
                        AySegmentedControl(options: PopoverView.allCases, label: \.title, selection: $view)
                            .fixedSize()
                            .accessibilityLabel("View")
                    }
                    refreshButton
                    settingsButton
                }
            }
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 14))
            .onChange(of: view) { detail = nil }

            if let open = openAccount {
                PopoverBackBar(title: "\(settings.shown(open.tab.name)) accounts", note: position(of: open.account, in: open.tab)) { detail = nil }
                    .padding(EdgeInsets(top: 0, leading: 14, bottom: 10, trailing: 14))
            } else if detail == .claudeMem {
                PopoverBackBar(title: "Quotas") { detail = nil }
                    .padding(EdgeInsets(top: 0, leading: 14, bottom: 10, trailing: 14))
            } else if !hasNoAccounts, tabs.count > 1 {
                PopoverTabs(tabs: tabs, select: select)
                    .padding(EdgeInsets(top: 0, leading: 14, bottom: 12, trailing: 14))
            }
        }
    }

    private func position(of account: Account, in tab: ProductTab) -> String? {
        guard tab.unpaused.count > 1, let index = tab.unpaused.firstIndex(where: { $0.id == account.id }) else { return nil }
        return "\(index + 1) of \(tab.unpaused.count)"
    }

    @ViewBuilder
    private var refreshButton: some View {
        // a score-line theme has its ? block here, which refreshes too
        if theme.headerStyle == .scoreLine {
            QuestionBlockButton(isSyncing: isRefreshing, action: refreshNow).help("Refresh (⌘R)")
                .keyboardShortcut("r")
        } else {
            AyIconButton(icon: "arrow.clockwise", label: isRefreshing ? "Refreshing" : "Refresh (⌘R)", action: refreshNow)
                .opacity(isRefreshing ? 0.45 : 1)
                .keyboardShortcut("r")
        }
    }

    private var settingsButton: some View {
        AyIconButton(icon: "gearshape", label: settingsHelp, action: { openSettings() })
            .keyboardShortcut(",")
            #if ENABLE_SPARKLE
            .overlay(alignment: .topTrailing) {
                if sparkleUpdater?.isUpdateAvailable == true { UpdateBadge().offset(x: 3, y: -3).allowsHitTesting(false) }
            }
            #endif
    }

    private var settingsHelp: String {
        #if ENABLE_SPARKLE
        if let version = sparkleUpdater?.availableVersion, sparkleUpdater?.isUpdateAvailable == true {
            return "Settings (⌘,). Update available: \(version)"
        }
        #endif
        return "Settings (⌘,)"
    }

    /// The selected tab as a game's score line: its name and status word,
    /// its first quota's coins, the tab's place, the minutes to its reset.
    private var scoreLine: ScoreLine {
        let badge = showsAll ? overview.badge : monitor.selectedBadge
        let status = badge.badgeText(in: theme)
        if showsAll {
            return ScoreLine(providerName: "All", status: status, quotas: overview.tightest.map { [$0] } ?? [], tab: 0)
        }
        let tabs = monitor.tabs
        let index = tabs.firstIndex { $0.contains(monitor.selectedProviderId) } ?? 0
        return ScoreLine(providerName: tabs.indices.contains(index) ? settings.shown(tabs[index].name) : "ay-bar",
                         status: status, quotas: selectedLogin?.snapshot?.quotas ?? [], tab: index + 1)
    }

    // MARK: - Tabs

    private var tabs: [PopoverTab] {
        let all = overview.isOffered ? [PopoverTab(id: PopoverTab.all, title: "All", help: "All providers (⌘0)", isSelected: showsAll)] : []
        return all + monitor.tabs.enumerated().map { index, tab in
            let name = settings.shown(tab.name)
            return PopoverTab(id: tab.id, title: name, help: index < 9 ? "\(name) (⌘\(index + 1))" : name,
                              isSelected: !showsAll && tab.contains(monitor.selectedProviderId),
                              isResting: restWhenEmpty.isResting(tab.provider))
        }
    }

    private func select(_ picked: PopoverTab) {
        detail = nil
        guard picked.id != PopoverTab.all else { return page = .all }
        page = .provider
        // a tab whose accounts are all paused opens on the first of them
        if let tab = monitor.tabs.first(where: { $0.id == picked.id }), !tab.contains(monitor.selectedProviderId),
           let first = tab.logins.first {
            monitor.selectedProviderId = first.id
        }
    }

    // MARK: - Content

    /// As tall as its page, up to the screen, and scrolling beyond that: the
    /// footer is always in sight.
    private var content: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) { shownPage }
        }
        .scrollBounceBehavior(.basedOnSize)
        // a mouse user's scroller would take width from the cards
        .scrollIndicators(.never)
        .ayEdgeFade()
        .frame(maxHeight: PopoverContentHeight.maxHeight(visibleScreenHeight: NSScreen.main?.visibleFrame.height ?? 800,
                                                         scale: popoverTextSize.scaled(1)))
        .id(scrollIdentity)
    }

    private var scrollIdentity: String {
        "\(view)-\(showsAll ? "all" : monitor.selectedTab?.id ?? "")-\(detail.map { "\($0)" } ?? "")-\(openCount)"
    }

    @ViewBuilder
    private var shownPage: some View {
        if let open = openAccount {
            AccountDetailPage(monitor: monitor, tab: open.tab, account: open.account, actions: actions,
                              sharePass: passes(of: open.account) == nil ? nil : { sharePass() },
                              isFetchingPass: open.account.guestPasses?.isFetching == true)
        } else if detail == .claudeMem {
            ClaudeMemDetail { detail = nil }
        } else if view == .models {
            ModelsPage(monitor: monitor, sessionMonitor: sessionMonitor, tab: showsAll ? nil : monitor.selectedTab)
        } else {
            GatewayLoginsCard()
            if hasNoAccounts {
                NoAccountsPage(providerIds: monitor.providers.all.map(\.id), addAccount: addAccount)
                setupHint
            } else {
                if let since = reach.silentSince {
                    GatewaySilentSection(host: reach.host, since: since, interval: settings.refreshInterval,
                                         isRefreshing: isRefreshing, tryAgain: refreshNow)
                }
                if showsAll { allPage } else if let tab = monitor.selectedTab { providerPage(tab) }
            }
            if sessionMonitor.hasActiveSession {
                SessionsCardView(sessionMonitor: sessionMonitor, focus: sessionFocus, onBroughtForward: onClose)
            }
        }
    }

    @ViewBuilder
    private var allPage: some View {
        switch settings.allPageStyle {
        case .accounts: AllAccountsPage(overview: overview, open: openCard)
        case .rings: OverviewPageView(overview: overview, open: openCard).popoverSection()
        case .bars: OverviewBarsPageView(overview: overview, open: openCard).popoverSection()
        }
        ClaudeMemSection { detail = .claudeMem }
        // the one read that adds every login up, on the one page about them all
        if settings.isShown(.weeklyRecap), recaps.recaps.values.contains(where: { !$0.isEmpty }) {
            RecapCardView(recaps: recaps.recaps) { monitor.providers.provider(id: $0)?.name ?? $0 }.popoverSection()
        }
    }

    @ViewBuilder
    private func providerPage(_ tab: ProductTab) -> some View {
        ProviderPage(monitor: monitor, tab: tab, reach: reach, actions: actions)
        if tab.unpaused.count == 1, let usage = tab.unpaused.first.flatMap(monitor.usage(of:)) {
            AccountExtras(usage: usage)
        }
        ClaudeMemSection { detail = .claudeMem }
        if settings.isShown(.today) {
            TodaySection(title: "Today", today: TodayUsage(of: tab.unpaused))
        }
    }

    /// With one provider on, the empty page also says what that one takes.
    @ViewBuilder
    private var setupHint: some View {
        if monitor.lineup.count == 1, let account = monitor.lineup.first {
            let setup = monitor.setupNotice(of: account)
            PopoverNotice(icon: "wrench.and.screwdriver", title: setup.title, detail: setup.text,
                          button: setup.url == nil ? nil : setup.button) {
                if let url = setup.url { NSWorkspace.shared.open(url) }
            }
            .popoverSection()
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            if let dashboard {
                AyButton("Open dashboard", kind: .outlined) { NSWorkspace.shared.open(dashboard) }
                    .keyboardShortcut("d").help("Open dashboard (⌘D)")
                    .fixedSize()
            }
            Text(updated).ayFont(11).foregroundStyle(theme.textTertiary).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(updated)
            if !hasNoAccounts { AyIconButton(icon: "plus", label: "Add account", size: 26, iconSize: 12, action: addAccount) }
            AyButton("Quit", kind: .plain) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q").help("Quit ay-bar (⌘Q)")
                .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.cardGradient)
        .overlay(alignment: .top) { AyDivider() }
    }

    private var dashboard: URL? {
        if hasNoAccounts { return nil }
        return (openAccount?.account ?? selectedLogin).flatMap(monitor.dashboardURL(of:))
    }

    /// The accounts the shown page is about
    private var shownAccounts: [Account] {
        if let open = openAccount { return [open.account] }
        return showsAll ? monitor.lineup : monitor.selectedTab?.unpaused ?? []
    }

    private var updated: String {
        if hasNoAccounts { return "No accounts yet" }
        return Freshness.line(shownAccounts)
    }

    // MARK: - Actions

    private var actions: AccountActions {
        AccountActions(monitor: monitor, open: { detail = .account($0.id) }, addAccount: addAccount)
    }

    /// A provider on the All page opens on its first account.
    private func openCard(_ card: OverviewCard) {
        if let first = card.firstLoginId { monitor.selectedProviderId = first }
        page = .provider
    }

    private var isRefreshing: Bool { shownAccounts.contains(where: \.isSyncing) }

    private func refreshNow() {
        guard !isRefreshing else { return }
        // Someone who installed a CLI a moment ago expects it to be picked
        // up now, not when the cached lookups lapse.
        BinaryLocator.invalidateCaches()
        Task { await refresh() }
    }

    /// Reads what is on screen again: All is every account, a tab its own.
    private func refresh(kind: RefreshKind = .interactive) async {
        if showsAll {
            await monitor.refreshAll(kind: kind)
            await monitor.readToday()
            if settings.isShown(.weeklyRecap) { await recaps.readIfStale() }
        } else if let tab = monitor.selectedTab {
            await monitor.refresh(tab, kind: kind)
        }
        await reach.check(after: shownAccounts)
    }

    /// The gateway's own sign-in, run from Settings
    private func addAccount() {
        SettingsRoute.shared.open(.gateway)
        openSettings()
        Task { await GatewayAccountsModel.shared.showProviders() }
    }

    /// Settings are a window of their own. The app has no Dock icon, so it is
    /// activated to bring the window forward.
    private func openSettings() {
        openWindow(id: "settings")
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Guest passes

    private var guestPasses: GuestPasses? { (openAccount?.account ?? selectedLogin)?.guestPasses }

    private func passes(of account: Account) -> GuestPasses? {
        account.guestPasses.flatMap { $0.isOffered(for: account.snapshot) ? $0 : nil }
    }

    private func sharePass() {
        guard let guestPasses, !guestPasses.isFetching else { return }
        Task {
            // a failure is kept in `error`, which the overlay shows
            if (try? await guestPasses.fetch()) != nil { showSharePass = true }
        }
    }

    // MARK: - Keyboard

    /// Shortcuts with no button of their own on every page: Escape, ⌘0 for
    /// All, ⌘1 to ⌘9 for the tabs, ⌘S for a guest pass.
    private var keyboardShortcuts: some View {
        ZStack {
            Button("Close", action: handleEscape).keyboardShortcut(.cancelAction)
            Button("All providers") {
                detail = nil
                page = .all
            }
            .keyboardShortcut("0")
            ForEach(1...9, id: \.self) { position in
                Button("Select provider \(position)") {
                    detail = nil
                    page = .provider
                    monitor.selectProvider(atPosition: position)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(position))))
            }
            if (openAccount?.account ?? selectedLogin).flatMap(passes(of:)) != nil {
                Button("Share Claude Code", action: sharePass).keyboardShortcut("s")
            }
        }
        .buttonStyle(.plain)
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    /// Escape backs out one level: an overlay, then a page, then the popover.
    private func handleEscape() {
        if showSharePass {
            showSharePass = false
        } else if let guestPasses, guestPasses.error != nil {
            guestPasses.clearError()
        } else if detail != nil {
            detail = nil
        } else {
            onClose?()
        }
    }

    // MARK: - Background Orbs

    private var backgroundOrbs: some View {
        GeometryReader { geo in
            ZStack {
                // Large purple orb
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                BaseTheme.purpleVibrant.opacity(colorScheme == .dark ? 0.4 : 0.15),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: 120
                        )
                    )
                    .frame(width: 240, height: 240)
                    .offset(x: -60, y: -80)
                    .blur(radius: 40)

                // Pink orb
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                BaseTheme.pinkHot.opacity(colorScheme == .dark ? 0.35 : 0.12),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: 100
                        )
                    )
                    .frame(width: 200, height: 200)
                    .offset(x: geo.size.width - 80, y: geo.size.height - 150)
                    .blur(radius: 30)
            }
        }
    }
}
