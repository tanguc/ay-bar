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
    @Environment(ClaudeMemWatch.self) private var claudeMem
    /// The popover's fonts and its width both resolve against this value, so
    /// they can never disagree about how big the popover is.
    @Environment(\.popoverTextSize) private var popoverTextSize
    @Environment(\.isPopoverShown) private var isShown
    #if ENABLE_SPARKLE
    @Environment(\.sparkleUpdater) private var sparkleUpdater
    #endif
    @Environment(\.openWindow) private var openWindow

    @State private var settings = AppSettings.shared
    @State var page: PopoverPage = .provider
    @State var view: PopoverView = .quotas
    /// A page over the tabs' own: an account
    @State var detail: PopoverDetail?
    @State private var showSharePass = false
    /// How many times the popover has closed. The window keeps this view alive
    /// between opens, so folding this into the scroll view's identity starts
    /// every open at the top.
    @State private var closeCount = 0
    @State var reach = GatewayReach()
    /// The person asked for new numbers before their source gives any: when it will
    @State private var askedTooSoon: Date?

    private var overview: Overview { Overview(monitor, name: monitor.label(of:)) }

    /// `Overview.isOffered`, without a card per provider or a read of any number
    private var offersAll: Bool { monitor.tabs.count { !$0.unpaused.isEmpty } >= 2 }

    /// All needs two providers; otherwise the provider.
    private var showsAll: Bool { page.shown(allOffered: offersAll, leaderboardOn: false) == .all }

    private var selectedLogin: Account? { monitor.selectedLogin }

    /// The account whose page is open, while it is still there to show
    private var openAccount: (account: Account, tab: ProductTab)? {
        guard case .account(let id) = detail,
              let tab = monitor.tabs.first(where: { $0.contains(id) }),
              let account = tab.logins.first(where: { $0.id == id }) else { return nil }
        return (account, tab)
    }

    /// An app that uses these accounts is installed, and its switch is on
    private var hasApps: Bool { claudeMem.state != .absent }

    /// Nothing on this Mac to read a limit with yet
    private var hasNoAccounts: Bool {
        // one that is off in the gateway has a card that says so
        if monitor.tabs.contains(where: { $0.paused.contains(where: \.isTurnedOff) }) { return false }
        return monitor.tabs.isEmpty || (!monitor.lineup.isEmpty && monitor.lineup.allSatisfy { $0.needsSetup && $0.isDefault && !$0.readsUsage })
    }

    var body: some View {
        ZStack {
            theme.backgroundGradient.ignoresSafeArea()
            if theme.showBackgroundOrbs { backgroundOrbs }

            VStack(spacing: 0) {
                header
                content
                // read here: a state only another view reads doesn't redraw it
                let asked = askedTooSoon
                RedrawsAlone { footer(asked) }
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
        .onAppear { page = settings.popoverOpensOn.page(onOpening: page) }
        // the next open starts at the top: made ready now, not on that click
        .onDisappear {
            detail = nil
            closeCount += 1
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
            // Passive: opening the popover is not explicit intent, so Codex in
            // RPC mode must not spawn `codex app-server` here before the session
            // was explicitly verified (issue #216).
            // beside the refresh: it reads the accounts it finds itself
            Task { await GatewayAccountFinder.shared?.look() }
            await refresh(kind: .passive)
            // nothing to show here: look whether there is anything elsewhere
            if monitor.lineup.allSatisfy({ $0.snapshot == nil || $0.showsKeptNumbers }) { await monitor.refreshUnread() }

            #if ENABLE_SPARKLE
            if sparkleUpdater?.automaticallyChecksForUpdates == true {
                sparkleUpdater?.checkForUpdatesInBackground()
            }
            #endif
        }
        .onChange(of: CountedLogins(monitor.lineup), initial: true) { old, new in
            prepareUsage()
            // a login that was linked to another account has nothing to show yet
            if isShown, old != new { Task { await monitor.readToday() } }
        }
        .onChange(of: monitor.selectedProviderId) {
            // its card was opened from the page that already read it
            if let open = openAccount, open.account.id == monitor.selectedProviderId { return }
            // Another product was picked while the popover is open. Background
            // refresh is the app's own loop, and an open reads for itself.
            if openAccount == nil { detail = nil }
            guard isShown else { return }
            Task { await GatewayAccountFinder.shared?.look() }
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
                HStack(spacing: 10) {
                    Image("AppMark").resizable().frame(width: 28, height: 28).accessibilityHidden(true)
                    HStack(spacing: 4) {
                        Text(settings.popoverTitle.shown)
                            .ayFont(13, .semibold)
                            .lineLimit(1)
                            .foregroundStyle(theme.textPrimary)
                    }
                    Spacer(minLength: 0)
                    if !hasNoAccounts || hasApps || view != .quotas {
                        AySegmentedControl(options: PopoverView.allCases.filter { $0 != .apps || hasApps }, label: \.title, selection: $view,
                                           badge: badge)
                            .fixedSize()
                            .accessibilityLabel("View")
                    }
                    RedrawsAlone { refreshButton }
                    settingsButton
                }
            }
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 14))
            .onChange(of: view) { detail = nil }
            // it went, or its switch did
            .onChange(of: hasApps) { if !hasApps, view == .apps { view = .quotas } }
            .onChange(of: shownAccounts.map(\.id)) { askedTooSoon = nil }

            if let open = openAccount {
                PopoverBackBar(title: "\(settings.shown(open.tab.name)) accounts", note: position(of: open.account, in: open.tab)) { detail = nil }
                    .padding(EdgeInsets(top: 0, leading: 14, bottom: 10, trailing: 14))
            } else if !hasNoAccounts, tabs.count > 1, view != .apps {
                PopoverTabs(tabs: tabs, select: select)
                    .padding(EdgeInsets(top: 0, leading: 14, bottom: 12, trailing: 14))
            }
        }
    }

    private func position(of account: Account, in tab: ProductTab) -> String? {
        let listed = tab.listed
        guard listed.count > 1, let index = listed.firstIndex(where: { $0.id == account.id }) else { return nil }
        return "\(index + 1) of \(listed.count)"
    }

    /// An app with a problem shows on every view
    private func badge(_ view: PopoverView) -> (color: Color, words: String)? {
        guard view == .apps, let health = claudeMem.state.health, health.level != .ok else { return nil }
        return (theme.color(health.level), "claude-mem: \(ClaudeMemWords.level(health))")
    }

    private var refreshButton: some View {
        AyIconButton(icon: "arrow.clockwise", label: isRefreshing ? "Refreshing" : "Refresh (⌘R)", isBusy: isRefreshing, action: refreshNow)
            .keyboardShortcut("r")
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

    // MARK: - Tabs

    private var tabs: [PopoverTab] {
        let all = offersAll ? [PopoverTab(id: PopoverTab.all, title: "All", help: "All providers (⌘0)", isSelected: showsAll)] : []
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
        monitor.selectTab(id: picked.id)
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
        "\(view)-\(showsAll ? "all" : monitor.selectedTab?.id ?? "")-\(detail.map { "\($0)" } ?? "")-\(closeCount)"
    }

    @ViewBuilder
    private var shownPage: some View {
        if let open = openAccount {
            AccountDetailPage(monitor: monitor, tab: open.tab, account: open.account, actions: actions,
                              sharePass: passes(of: open.account) == nil ? nil : { sharePass() },
                              isFetchingPass: open.account.guestPasses?.isFetching == true,
                              gatewayIsSilent: reach.silentSince != nil)
        } else if view == .apps {
            ClaudeMemPage(state: claudeMem.state)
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
                if showsAll { RedrawsAlone { allPage } } else if let tab = monitor.selectedTab { providerPage(tab) }
            }
            if sessionMonitor.hasActiveSession {
                SessionsCardView(sessionMonitor: sessionMonitor, focus: sessionFocus, onBroughtForward: onClose)
            }
        }
    }

    private func state(_ login: OverviewCard.Login) -> AccountState {
        monitor.login(id: login.id).map(AccountState.of) ?? .loading
    }

    @ViewBuilder
    private var allPage: some View {
        switch settings.allPageStyle {
        case .accounts: AllAccountsPage(overview: overview, gatewayIsSilent: reach.silentSince != nil,
                            state: state, open: openCard)
        case .rings: OverviewPageView(overview: overview, state: state, open: openCard).popoverSection()
        case .bars: OverviewBarsPageView(overview: overview, state: state, open: openCard).popoverSection()
        }
        // the one read that adds every login up, on the one page about them all
        if settings.isShown(.weeklyRecap), recaps.recaps.values.contains(where: \.isWorthShowing) {
            RedrawsAlone {
                let places = UsageTotal(monitor.lineup.compactMap(\.usageHistory)).places
                RecapCardView(recaps: recaps.recaps, places: places.count > 1 ? UsageWords.places(places) : nil) { monitor.providers.provider(id: $0)?.name ?? $0 }.popoverSection()
            }
        }
    }

    @ViewBuilder
    private func providerPage(_ tab: ProductTab) -> some View {
        ProviderPage(monitor: monitor, tab: tab, reach: reach, actions: actions)
        RedrawsAlone {
            if tab.unpaused.count == 1, let usage = tab.unpaused.first.flatMap(monitor.usage(of:)) {
                AccountExtras(usage: usage)
            }
        }
        if settings.isShown(.today) {
            TodaySection(title: "Today", accounts: tab.unpaused)
        }
    }

    /// With one provider on, the empty page also says what that one takes.
    @ViewBuilder
    private var setupHint: some View {
        if monitor.lineup.count == 1, let account = monitor.lineup.first {
            if let command = account.signInCommand, AccountState.of(account) == .notSignedIn {
                PopoverNotice(icon: "person.crop.circle", title: "Not signed in to \(settings.shown(account.displayName))",
                              detail: "Sign in here, or run \(command) in a terminal.", button: "Sign in") { signIn(account) }
                    .popoverSection()
            } else {
                let setup = monitor.shownSetup(of: account)
                PopoverNotice(icon: "wrench.and.screwdriver", title: setup.title, detail: setup.text,
                              button: setup.url == nil ? nil : setup.button) {
                    if let url = setup.url { NSWorkspace.shared.open(url) }
                }
                .popoverSection()
            }
        }
    }

    // MARK: - Footer

    private func footer(_ askedTooSoon: Date?) -> some View {
        HStack(spacing: 8) {
            if let dashboard {
                AyButton("Dashboard", kind: .outlined) { NSWorkspace.shared.open(dashboard) }
                    .keyboardShortcut("d").help("Open the provider's dashboard (⌘D)")
                    .fixedSize()
            }
            if hasBackOffice {
                AyButton("Back office", kind: .outlined) {
                    Task { if let page = await reach.backOfficeToOpen() { NSWorkspace.shared.open(page) } }
                }
                    .keyboardShortcut("b").help("Open the back office of your gateway (⌘B)")
                    .fixedSize()
            }
            let updated = updated(askedTooSoon)
            ViewThatFits(in: .horizontal) {
                Text(updated).lineLimit(1)
                Text(Freshness.short(updated)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .ayFont(11).foregroundStyle(theme.textTertiary)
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
        if hasNoAccounts || view == .apps { return nil }
        return (openAccount?.account ?? selectedLogin).flatMap(monitor.dashboardURL(of:))
    }

    /// Only for somebody who has a gateway
    private var hasBackOffice: Bool { reach.backOffice != nil && monitor.lineup.contains(where: \.readsThroughGateway) }

    /// The accounts the shown page is about
    private var shownAccounts: [Account] {
        if let open = openAccount { return [open.account] }
        return showsAll ? monitor.lineup : monitor.selectedTab?.unpaused ?? []
    }

    private func updated(_ askedTooSoon: Date?) -> String {
        if view == .apps { return claudeMem.lastRead.map { "Updated \(QuotaTime.briefly($0))" } ?? "Not updated yet" }
        if hasNoAccounts { return isLookingForAccounts ? "Looking for accounts" : "No accounts yet" }
        return Freshness.line(shownAccounts, nextRead: askedTooSoon.flatMap { $0 > Date() ? $0 : nil })
    }

    /// Every group of accounts a tab adds up, known before it is opened, so
    /// that one stream has the numbers of all of them.
    private func prepareUsage() {
        let tabs = monitor.tabs.map { UsageTotal($0.unpaused.compactMap(\.usageHistory)).gateway }
        let all = UsageTotal(monitor.lineup.compactMap(\.usageHistory)).gateway
        let groups = (tabs + [all]).compactMap(\.self)
        groups.first?.show(groups.map { [$0] })
    }

    // MARK: - Actions

    private var actions: AccountActions {
        AccountActions(monitor: monitor, open: open, signIn: signIn)
    }

    private func open(_ account: Account) {
        detail = .account(account.id)
        monitor.selectProvider(id: account.id)
    }

    /// A provider on the All page opens as its tab does.
    private func openCard(_ card: OverviewCard) {
        monitor.selectTab(id: card.id)
        page = .provider
    }

    private var isRefreshing: Bool {
        if view == .apps { return claudeMem.isReading }
        return shownAccounts.contains(where: \.isSyncing) || isLookingForAccounts
    }

    /// Nothing to show yet, and ay-gateway is asked what it has
    private var isLookingForAccounts: Bool { hasNoAccounts && GatewayAccountFinder.shared?.isLooking == true }

    private func refreshNow() {
        guard !isRefreshing else { return }
        if view == .apps {
            Task { await claudeMem.readNow() }
            return
        }
        askedTooSoon = Freshness.nextRead(shownAccounts) { monitor.product(of: $0)?.nextRead(of: $0) }
        // Someone who installed a CLI a moment ago expects it to be picked
        // up now, not when the cached lookups lapse.
        BinaryLocator.invalidateCaches()
        Task { await GatewayAccountFinder.shared?.look() }
        Task { await refresh() }
    }

    /// Reads what is on screen again: All is every account, a tab its own.
    /// Usage is read beside it, not after the slowest account.
    private func refresh(kind: RefreshKind = .interactive) async {
        if showsAll {
            async let numbers: Void = monitor.refreshAll(kind: kind)
            async let today: Void = monitor.readToday()
            if settings.isShown(.weeklyRecap) { await recaps.readIfStale() }
            _ = await (numbers, today)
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

    /// An account the gateway signs in starts right away, in Settings. One with
    /// a sign-in of its own has it on its provider's page.
    private func signIn(_ account: Account) {
        if let product = monitor.product(of: account),
           let signIn = GatewaySignIn.of(account, in: product, name: monitor.cardLabel(of: account)) {
            GatewayAccountsModel.shared.begin(signIn)
            SettingsRoute.shared.open(.gateway, item: .gatewayAccounts)
        } else {
            SettingsRoute.shared.open(.providers, provider: account.providerId, addsAccount: account.isDefault && account.signInCommand != nil)
        }
        openSettings()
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
                showQuotas()
                page = .all
            }
            .keyboardShortcut("0")
            ForEach(1...9, id: \.self) { position in
                Button("Select provider \(position)") {
                    showQuotas()
                    page = .provider
                    monitor.selectProvider(atPosition: position)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(position))))
            }
            RedrawsAlone {
                if (openAccount?.account ?? selectedLogin).flatMap(passes(of:)) != nil {
                    Button("Share Claude Code", action: sharePass).keyboardShortcut("s")
                }
            }
        }
        .buttonStyle(.plain)
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    /// The provider tabs are on Quotas and Models, not on Apps
    private func showQuotas() {
        detail = nil
        if view == .apps { view = .quotas }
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

/// A part of the popover that follows its own numbers: what `content` reads
/// from an account or a usage history redraws this part, not the whole popover.
/// A view's own `@State` must also be read outside of it.
private struct RedrawsAlone<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}
