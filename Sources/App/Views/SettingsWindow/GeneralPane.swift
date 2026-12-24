import SwiftUI
import Domain
import Infrastructure

/// General: startup, refresh and what the popover shows.
struct GeneralPane: View {
    @Environment(ClaudeMemWatch.self) private var claudeMem
    @State private var settings = AppSettings.shared
    /// Kept while the pane is open: a drawn notch switched off here can be
    /// switched on again
    @State private var showsNotch = MacHardware.offersNotch(AppSettings.shared)

    var body: some View {
        SettingsPane(title: "General", subtitle: "Startup, refresh and what the popover shows.") {
            SettingsGroup("Startup") {
                SettingsToggle(.launchAtLogin, subtitle: "Start ay-bar when you sign in to your Mac.", isOn: $settings.launchAtLogin)
                SettingsChoice(.opensOn, subtitle: "Where the popover lands each time it opens.",
                               options: PopoverOpensOn.allCases, selection: $settings.popoverOpensOn) {
                    $0 == .all ? "All providers" : "Where I left it"
                }
            }

            SettingsGroup("Refresh") {
                SettingsChoice(.refreshEvery, subtitle: "How often ay-bar asks for new numbers.",
                               options: RefreshInterval.settingsOrder, selection: $settings.refreshInterval) { $0.settingsLabel }
                if settings.refreshInterval.isEnabled {
                    SettingsToggle(.refreshFaster,
                                   subtitle: "Waits half as long while a quota is being used, down to a minute.",
                                   isOn: $settings.adaptiveRefreshEnabled)
                }
            }

            SettingsGroup("In the popover", subtitle: "What the popover and its Models tab show.") {
                ForEach(UsageSection.allCases, id: \.self) { section in
                    SettingsToggle(section.item, subtitle: section.subtitle, isOn: Binding(
                        get: { settings.isShown(section) },
                        set: { settings.setShown(section, $0) }
                    ))
                }
                SettingsToggle(.claudeMem,
                               subtitle: claudeMem.installed
                                   ? "Usage and health of its worker on the Apps tab, read once a minute. Off, it is not read at all."
                                   : "Not found on this Mac. The Apps tab appears once it is installed.",
                               isOn: $settings.claudeMemEnabled)
                SettingsChoice(.allPageStyle, subtitle: "How a provider reads on the All page.",
                               options: AllPageStyle.allCases, selection: $settings.allPageStyle) { $0.displayLabel }
                SettingsToggle(.hideEmails,
                               subtitle: "Also in lists and the menu bar: an account without a name becomes Claude 1, Claude 2.",
                               isOn: $settings.hideAccountEmail)
            }

            if showsNotch {
                SettingsGroup("Notch") {
                    SettingsToggle(.notch, subtitle: "Show Claude Code sessions and low quotas in the notch.", isOn: $settings.notchEnabled)
                    if settings.notchEnabled {
                        SettingsChoice(.notchWhenIdle, subtitle: "Keep the quota in the notch, or hide it until something happens.",
                                       options: NotchWhenIdle.allCases, selection: $settings.notchWhenIdle) {
                            $0 == .hide ? "Hide" : "Show the quota"
                        }
                    }
                }
            }

            if MacHardware.hasTouchBar {
                SettingsGroup("Touch Bar") {
                    SettingsToggle(.touchBar, subtitle: "Show the tightest quota on the Touch Bar.", isOn: $settings.touchBarEnabled)
                }
            }
        }
        .onAppear { claudeMem.recheck() }
        .onChange(of: settings.claudeMemEnabled) { claudeMem.restart() }
    }
}

extension RefreshInterval {
    /// Shortest first, *Manual* last.
    static var settingsOrder: [RefreshInterval] { allCases.filter(\.isEnabled) + allCases.filter { !$0.isEnabled } }

    var settingsLabel: String { seconds.map { "\($0 / 60) min" } ?? "Manual" }
}

/// A usage section's name and line in Settings: the App's words, never the
/// section's own.
private extension UsageSection {
    var item: SettingsItem {
        switch self {
        case .today: .today
        case .lastThirtyDays: .lastThirtyDays
        case .lastYear: .lastYear
        case .modelMix: .modelMix
        case .projectMix: .projectMix
        case .weeklyRecap: .weeklyRecap
        }
    }

    var subtitle: String {
        switch self {
        case .today: "Cost, tokens and working time against yesterday."
        case .lastThirtyDays: "The daily chart."
        case .lastYear: "The year as a heatmap."
        case .modelMix: "Which models you use most."
        case .projectMix: "Where your usage went, by folder."
        case .weeklyRecap: "This week against last week, on the All page."
        }
    }
}
