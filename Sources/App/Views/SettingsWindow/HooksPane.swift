import SwiftUI
import Domain
import Infrastructure

/// Hooks: Claude Code tells ay-bar what its sessions do. The switch installs
/// or removes them, and a `.hookSettingsChanged` notification makes the app
/// start or stop the server that hears them.
struct HooksPane: View {
    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared

    @State private var isOn = AppSettings.shared.hook.isHookEnabled()
    @State private var isInstalled = false
    @State private var problem: String?

    var body: some View {
        SettingsPane(title: "Hooks", subtitle: "Claude Code tells ay-bar when a session works, waits or ends.") {
            SettingsGroup {
                SettingsToggle(.claudeCodeHooks,
                               subtitle: "Adds hooks to ~/.claude/settings.json. Hooks from other tools stay as they are.",
                               isOn: Binding(get: { isOn }, set: { apply($0) }))
                HStack(spacing: 6) {
                    AyDot(color: isInstalled ? theme.dotHealthy : theme.textTertiary, size: 6)
                    Text(isInstalled ? "Installed" : "Not installed").ayFont(12).foregroundStyle(theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .settingsRowPadding()
                if let problem {
                    SettingsNote(problem, tone: .error).settingsRowPadding()
                }
            }

            SettingsGroup("What they feed") {
                SettingsRow(title: "Claude Code sessions", subtitle: "In the popover: what each one is doing, its agents and its tasks.") {}
                SettingsRow(title: "Notch live activity", subtitle: "Switched in General.") {}
                SettingsRow(title: "Notifications", subtitle: "When a session starts, ends or, if you ask for it in Notify, waits for you.") {}
            }
        }
        .onAppear { isInstalled = HookInstaller.isInstalled() }
    }

    private func apply(_ wanted: Bool) {
        guard wanted != isOn else { return }
        problem = nil
        do {
            if wanted {
                try HookInstaller.install()
            } else {
                try HookInstaller.uninstall()
            }
            settings.hook.setHookEnabled(wanted)
            isOn = wanted
            isInstalled = HookInstaller.isInstalled()
            NotificationCenter.default.post(name: .hookSettingsChanged, object: nil, userInfo: ["enabled": wanted])
        } catch {
            problem = error.localizedDescription
            AppLog.hooks.error("Hook \(wanted ? "install" : "uninstall") failed: \(error.localizedDescription)")
        }
    }
}
