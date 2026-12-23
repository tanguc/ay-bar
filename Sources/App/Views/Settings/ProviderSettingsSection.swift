import SwiftUI
import Domain
import Providers

/// A provider's region, key, data folder and so on: its form, drawn from
/// its definition. Values here are the provider's, and the default login's;
/// an added login keeps the values *Add Account* gave it. Saving runs every
/// login with the new value from the next refresh.
struct ProviderSettingsSection: View {
    let provider: Provider
    @State private var entered: [String: String] = [:]
    @State private var problem: String?
    @State private var saved = false

    var body: some View {
        SettingsGroup("Settings") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(provider.definition.defaultLoginSettings) { setting in
                    let kept = provider.configuration.hasSaved(setting, for: provider.defaultAccount)
                    HStack(alignment: .bottom, spacing: 8) {
                        SettingField(setting: setting, value: Binding(
                            get: { entered[setting.id] ?? provider.configuration.value(of: setting, for: provider.defaultAccount) ?? "" },
                            set: { entered[setting.id] = $0; saved = false }
                        ), secretPlaceholder: kept ? "Saved. Type to replace it" : nil)
                        if kept {
                            // forgets what is saved: a key leaves the vault, a value goes back to its default
                            AyButton("Clear", height: 28) { clear(setting) }
                                .accessibilityLabel("Clear \(setting.label)")
                        }
                    }
                }
                if let problem { SettingsNote(problem, tone: .error) }
                HStack(spacing: 10) {
                    AyButton("Save", kind: .main, height: 24) { save() }.disabled(entered.isEmpty)
                    if saved { SettingsNote("Saved", tone: .good) }
                }
            }
            .settingsRowPadding()
        }
        .settingsItem(.providerForm)
    }

    private func clear(_ setting: Setting) {
        do {
            try provider.configuration.set(setting.id, to: nil)
            entered[setting.id] = nil
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    private func save() {
        do {
            for (id, value) in entered { try provider.configuration.set(id, to: value) }
            entered = [:]
            problem = nil
            saved = true
        } catch {
            problem = error.localizedDescription
        }
    }
}
