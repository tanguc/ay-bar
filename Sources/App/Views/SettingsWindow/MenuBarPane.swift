import SwiftUI
import Domain
import Infrastructure

/// Menu bar: how the item looks, whose quota it shows and what it warns about.
struct MenuBarPane: View {
    let monitor: QuotaMonitor

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(RestWhenEmpty.self) private var restWhenEmpty
    @Environment(GatewayLogins.self) private var gatewayLogins
    @State private var settings = AppSettings.shared

    private var chosen: [Account] { settings.menuBarProviderIds.compactMap { monitor.login(id: $0) } }
    private var isNumbers: Bool { settings.menuBarStyle == .numbers }

    var body: some View {
        SettingsPane(title: "Menu bar", subtitle: "What the menu bar item shows at a glance.") {
            preview

            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: SettingsItem.menuBarStyle.title)
                HStack(alignment: .top, spacing: 10) {
                    ForEach(MenuBarStyle.allCases, id: \.self) { style in
                        StyleCard(style: style, isSelected: settings.menuBarStyle == style) {
                            settings.menuBarStyle = style
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .settingsItem(.menuBarStyle)

            SettingsGroup("What to show") {
                SettingsChoice(.menuBarShows, subtitle: "The account closest to its limit, up to three of your choice, or the one you last opened in the popover.",
                               options: MenuBarShows.allCases, selection: $settings.menuBarShows) {
                    switch $0 {
                    case .tightest: "Tightest quota"
                    case .chosen: "My choice"
                    case .lastViewed: "Last viewed"
                    }
                }
                if settings.menuBarShows == .chosen { accounts }
                if settings.menuBarShows != .tightest, settings.menuBarStyle != .icon {
                    SettingsToggle(.accountNames, subtitle: "When a provider has more than one account.",
                                   isOn: $settings.menuBarAccountLabelsEnabled)
                }
                SettingsChoice(.usageDisplay, subtitle: "What a percentage means, here and in the popover.",
                               options: UsageDisplayMode.allCases, selection: $settings.usageDisplayMode) { mode in
                    switch mode {
                    case .remaining: "What is left"
                    case .used: "What is used"
                    case .pace: "Pace"
                    }
                }
            }

            if settings.menuBarShows == .chosen {
                ForEach(chosen, id: \.id) { account in
                    MenuBarAccountCard(account: account, name: monitor.lineupLabel(of: account), settings: settings)
                }
            }

            if isNumbers {
                SettingsGroup("Numbers", subtitle: "One of the first two stays on.") {
                    SettingsToggle(.percentage, subtitle: "5% for each quota it shows.", isOn: $settings.numbersShowPercentage)
                    SettingsToggle(.resetTime, subtitle: "5% · 16h instead of 5%.", isOn: $settings.numbersShowResetTime)
                    SettingsToggle(.providerLogo, subtitle: "In front of its numbers, even when it is the only one.",
                                   isOn: $settings.menuBarProviderLogoEnabled)
                    SettingsToggle(.nativeIcons, subtitle: "Provider logos in the menu bar's own black or white.",
                                   isOn: $settings.nativeMenuBarIconsEnabled)
                }
            }

            SettingsGroup("Alerts") {
                SettingsToggle(.brokenLoginPlug, subtitle: "An orange plug sits next to the item until the login works again.",
                               isOn: $settings.menuBarShowsBrokenLogin)
                SettingsToggle(.dimOldNumbers, subtitle: "Dims the item when the last refresh is older than \(oldAfterMinutes) min.",
                               isOn: $settings.menuBarDimsOldNumbers)
            }
        }
    }

    /// The item as it is right now, on a strip of menu bar.
    private var preview: some View {
        HStack(spacing: 14) {
            Text("Preview").ayFont(11.5).foregroundStyle(theme.textTertiary)
            Spacer(minLength: 0)
            MenuBarItemPreview(content: MenuBarItemReader(monitor: monitor, settings: settings, restWhenEmpty: restWhenEmpty,
                                                          gatewayLogins: gatewayLogins)
                .read(isDark: colorScheme == .dark, at: .now).0)
                .padding(.horizontal, 9)
                .frame(minHeight: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(theme.raised))
            Text(Date.now, format: .dateTime.weekday().day().month().hour().minute())
                .ayFont(12.5)
                .foregroundStyle(theme.textPrimary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
    }

    /// When the item's numbers count as old: `MenuBarItemReader` waits one and
    /// a half refreshes for someone who refreshes less often.
    private var oldAfterMinutes: Int {
        max(Int(MenuBarItemReader.oldAfter), settings.refreshInterval.seconds.map { $0 * 3 / 2 } ?? 0) / 60
    }

    private var accounts: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(SettingsItem.menuBarAccounts.title).ayFont(13, .medium).foregroundStyle(theme.textPrimary)
                Spacer(minLength: 0)
                Text("\(settings.menuBarProviderIds.count) of 3").ayFont(11.5).foregroundStyle(theme.textTertiary)
            }
            SettingsPills(options: monitor.lineup.map(\.id),
                          label: { id in monitor.login(id: id).map(monitor.lineupLabel(of:)) ?? id },
                          isSelected: { settings.menuBarProviderIds.contains($0) },
                          isEnabled: { settings.menuBarProviderIds.contains($0) ? settings.menuBarProviderIds.count > 1
                                                                                 : settings.menuBarProviderIds.count < 3 }) { id in
                let ids = settings.menuBarProviderIds
                settings.setMenuBarProviderIds(ids.contains(id) ? ids.filter { $0 != id } : ids + [id])
            }
        }
        .settingsRowPadding()
        .settingsItem(.menuBarAccounts)
    }
}

/// One look of the item, drawn on a menu bar, with what it does.
private struct StyleCard: View {
    let style: MenuBarStyle
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    private var sample: StatusItemLabelDriver.LabelContent {
        var content = StatusItemLabelDriver.LabelContent.sample(style, themeModeId: AppSettings.shared.themeMode)
        content.isDarkAppearance = colorScheme == .dark
        return content
    }

    private var title: String {
        switch style {
        case .blocks: "Blocks"
        case .numbers: "Numbers"
        case .icon: "Icon only"
        }
    }

    private var about: String {
        switch style {
        case .blocks: "5-hour on top, week below. Orange when one runs low."
        case .numbers: "Up to 3 accounts as 5% · 16h."
        case .icon: "The ay-bar mark. An orange plug when something needs you."
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(theme.well)
                    .frame(height: 26)
                    .overlay { MenuBarItemPreview(content: sample).accessibilityHidden(true) }
                Text(title).ayFont(13, .semibold).foregroundStyle(theme.textPrimary)
                Text(about)
                    .ayFont(11.5)
                    .foregroundStyle(theme.textTertiary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ayCard(radius: AySize.settingsCardRadius, isRaised: isHovering && !isSelected)
            .overlay(RoundedRectangle(cornerRadius: AySize.settingsCardRadius)
                .strokeBorder(isSelected ? theme.accentPrimary : .clear, lineWidth: 2))
            .contentShape(.rect)
        }
        .ayButtonStyle(radius: AySize.settingsCardRadius)
        .onHover { isHovering = $0 }
        .accessibilityLabel("\(title). \(about)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Which quotas of an account the item shows, and how two of them share it.
private struct MenuBarAccountCard: View {
    let account: Account
    /// The name the lineup prints for it: its product's to say.
    let name: String
    @Bindable var settings: AppSettings

    private var config: MenuBarProviderSettings { settings.menuBarConfiguration(for: account.id) }
    private var quotas: [UsageQuota] { account.snapshot?.quotas ?? [] }
    private var firstKey: String { quotas.first?.quotaType.quotaKey ?? "" }
    private var primaryKey: String { config.primaryQuotaKey.isEmpty ? firstKey : config.primaryQuotaKey }
    private var isPrimaryGone: Bool {
        !quotas.isEmpty && !config.primaryQuotaKey.isEmpty && !quotas.contains { $0.quotaType.quotaKey == config.primaryQuotaKey }
    }

    /// Blocks always draw two bars; the Touch Bar has the second quota too
    private var showsSecond: Bool {
        settings.menuBarStyle == .numbers || MacHardware.hasTouchBar && settings.touchBarEnabled
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<MenuBarProviderSettings, Value>) -> Binding<Value> {
        Binding(get: { config[keyPath: keyPath] }, set: { value in
            var updated = config
            updated[keyPath: keyPath] = value
            let primary = updated.primaryQuotaKey.isEmpty ? firstKey : updated.primaryQuotaKey
            // the same quota twice says nothing
            if !primary.isEmpty && updated.secondaryQuotaKey == primary { updated.secondaryQuotaKey = "" }
            settings.setMenuBarConfiguration(updated, for: account.id)
        })
    }

    private func label(_ key: String) -> String {
        quotas.first { $0.quotaType.quotaKey == key }.map { QuotaLabel($0).name } ?? (key.isEmpty ? "None" : "Unavailable")
    }

    private var note: String? {
        if account.isPaused { return "Updates are paused. Resume them in Providers to see its numbers." }
        if account.isTurnedOff { return "Turned off in the gateway. Turn it on to see its numbers." }
        return quotas.isEmpty ? "No numbers yet. What you chose is kept." : nil
    }

    var body: some View {
        SettingsGroup(name) {
            if let note { SettingsNote(note).settingsRowPadding() }
            if !quotas.isEmpty {
                SettingsRow(title: "Quota", subtitle: isPrimaryGone ? "The one you chose is gone. Choose another." : nil) {
                    SettingsPicker(label: "Quota of \(name)",
                                   selection: Binding(get: { primaryKey }, set: { binding(\.primaryQuotaKey).wrappedValue = $0 }),
                                   options: quotas.map(\.quotaType.quotaKey), name: label)
                }
                if showsSecond, quotas.count > 1 || !config.secondaryQuotaKey.isEmpty {
                    SettingsRow(title: "Second quota", subtitle: "Next to the first, in the Numbers style.") {
                        SettingsPicker(label: "Second quota of \(name)", selection: binding(\.secondaryQuotaKey),
                                       options: [""] + quotas.map(\.quotaType.quotaKey).filter { $0 != primaryKey }, name: label)
                    }
                }
            }
            if showsSecond, !config.secondaryQuotaKey.isEmpty {
                SettingsRow(title: "Stack the two", subtitle: "Two smaller lines, half as wide.") {
                    AySwitch("Stack the two quotas of \(name)", isOn: binding(\.stacked))
                }
                if config.stacked {
                    SettingsRow(title: "Size of the stacked lines") {
                        AySegmentedControl(options: MenuBarStackedSize.allCases, label: { $0.displayLabel },
                                           selection: Binding(get: { MenuBarStackedSize(storedRawValue: config.stackedSize) },
                                                              set: { binding(\.stackedSize).wrappedValue = $0.rawValue }),
                                           isOnCard: true, fontSize: 12)
                            .fixedSize()
                    }
                }
            }
        }
    }
}
