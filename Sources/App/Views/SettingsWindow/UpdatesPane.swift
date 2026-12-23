import AppKit
import SwiftUI
import Infrastructure

/// Updates: the version, how new ones are found, and what changed. A build
/// without Sparkle never looks for updates, and says so.
struct UpdatesPane: View {
    /// How many changes are listed; the changelog has the rest
    private static let most = 12
    private static let changelog = URL(string: "https://github.com/tanguc/ay-bar/blob/main/CHANGELOG.md")!
    private static let releases = URL(string: "https://github.com/tanguc/ay-bar/releases")!

    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared
    private let notes: ReleaseNotes?

    #if ENABLE_SPARKLE
    @Environment(\.sparkleUpdater) private var sparkleUpdater
    #endif

    init(notes: ReleaseNotes? = .bundled(for: UpdateStatus.installedVersion)) {
        self.notes = notes
    }

    var body: some View {
        SettingsPane(title: "Updates", subtitle: "Version, channel and release notes.") {
            #if ENABLE_SPARKLE
            if let sparkleUpdater, sparkleUpdater.isAvailable {
                updates(sparkleUpdater)
            } else {
                installedOnly
            }
            #else
            installedOnly
            #endif

            if let notes {
                SettingsGroup(notes.title) {
                    AyButton("All changes", height: 24) { NSWorkspace.shared.open(Self.changelog) }
                } content: {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(notes.lines.prefix(Self.most), id: \.self) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 11) {
                                Circle().fill(theme.textTertiary).frame(width: 4, height: 4).offset(y: -3).accessibilityHidden(true)
                                Text((try? AttributedString(markdown: line)) ?? AttributedString(line))
                                    .ayFont(12.5)
                                    .foregroundStyle(theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if notes.lines.count > Self.most {
                            SettingsNote("And \(notes.lines.count - Self.most) more.")
                        }
                    }
                    .padding(14)
                }
                .settingsItem(.whatChanged)
            }
        }
    }

    private var installedOnly: some View {
        SettingsGroup {
            SettingsRow(title: "ay-bar \(UpdateStatus.installedVersion)", subtitle: "This build doesn't look for updates. New versions are on GitHub.") {
                AyButton("Open releases", height: 24) { NSWorkspace.shared.open(Self.releases) }
            }
            .settingsItem(.checkNow)
        }
    }

    #if ENABLE_SPARKLE
    private func updates(_ updater: SparkleUpdater) -> some View {
        let status = UpdateStatus(updater: updater)
        return SettingsGroup {
            SettingsRow(title: "ay-bar \(status.currentVersion)", subtitle: "\(status.summary) \(lastCheck(updater))") {
                AyButton(status.buttonTitle, kind: status.availableVersion == nil ? .normal : .main, height: 24,
                         isBusy: updater.isCheckingForUpdates, busyTitle: "Checking") { updater.checkForUpdates() }
                    .disabled(!updater.canCheckForUpdates)
            }
            .settingsItem(.checkNow)
            SettingsChoice(.updateChannel, subtitle: "Beta gets new features before they are finished.", options: [false, true],
                           selection: $settings.receiveBetaUpdates) { $0 ? "Beta" : "Stable" }
            SettingsToggle(.checkAutomatically, subtitle: "Looks for new versions in the background.",
                           isOn: Binding(get: { updater.automaticallyChecksForUpdates }, set: { updater.automaticallyChecksForUpdates = $0 }))
            SettingsToggle(.installAutomatically, subtitle: "Downloads a new version and installs it when ay-bar quits.",
                           isOn: Binding(get: { updater.automaticallyInstallsUpdates }, set: { updater.automaticallyInstallsUpdates = $0 }))
                .disabled(!updater.automaticallyChecksForUpdates)
        }
    }

    private func lastCheck(_ updater: SparkleUpdater) -> String {
        guard let date = updater.lastUpdateCheckDate else { return "Not checked yet." }
        return "Last checked \(date.formatted(date: .abbreviated, time: .shortened))."
    }
    #endif
}
