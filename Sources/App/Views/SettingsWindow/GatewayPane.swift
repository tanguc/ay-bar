import SwiftUI
import Domain
import Infrastructure

/// Gateway pane: the gateway's accounts, with "Add account", and its plugins
/// with an on/off switch each. The
/// gateway persists the choice to its config and reloads without a restart,
/// so ay-bar only shows what the gateway reports and sends the change.
///
/// The management key is the gateway's own secret, not the client key ay-bar
/// reads usage with. It is kept in ay-bar's app credentials, like the other
/// secrets typed into the app.
struct GatewayPane: View {
    @Environment(\.appTheme) private var theme

    private let model = GatewayPluginsModel.shared

    @State private var keyField = ""
    @State private var showKey = false

    var body: some View {
        SettingsPane(
            title: "Gateway",
            subtitle: "Sign accounts in to the ay-gateway and switch its plugins on and off from here."
        ) {
            keyCard
            GatewayAccountsCard()
            pluginsCard
        }
        .task {
            await model.refresh()
            // after the plugins: a key they found wrong stops this call too
            await GatewayAccountsModel.shared.refreshAccounts()
        }
    }

    // MARK: - Key

    private var keyCard: some View {
        SettingsCard {
            SettingsRow(title: "Gateway", subtitle: model.gatewayAddress) {
                EmptyView()
            }
            .accessibilityElement(children: .combine)

            SettingsRowDivider()

            HStack {
                SettingsFieldLabel(text: "MANAGEMENT KEY")
                Spacer()
                if model.hasKey {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9))
                        Text("Saved")
                            .font(theme.font(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(theme.statusHealthy)
                }
            }
            .padding(.bottom, 6)

            HStack(spacing: 6) {
                Group {
                    if showKey {
                        TextField("", text: $keyField, prompt: prompt(model.hasKey ? "saved, type a new one to replace it" : "remote-management.secret-key"))
                    } else {
                        SecureField("", text: $keyField, prompt: prompt(model.hasKey ? "saved, type a new one to replace it" : "remote-management.secret-key"))
                    }
                }
                .textFieldStyle(.plain)
                .font(theme.font(size: 12, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(fieldBackground)
                .onSubmit(saveKey)

                Button {
                    showKey.toggle()
                } label: {
                    Image(systemName: showKey ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(theme.glassBackground))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showKey ? "Hide management key" : "Show management key")
            }

            HStack(spacing: 8) {
                SettingsActionButton(title: "Save Key", iconName: "key.fill", action: saveKey)
                    .disabled(keyField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if model.hasKey {
                    SettingsActionButton(title: "Clear Key", iconName: "trash", style: .destructive) {
                        keyField = ""
                        model.clearKey()
                        GatewayAccountsModel.shared.forget()
                    }
                }
                Spacer()
            }
            .padding(.top, 10)

            note("This is the gateway's management secret, not the client key ay-bar reads usage with. The gateway only accepts it from this Mac unless remote-management.allow-remote is on. It is kept in ay-bar's app credentials (~/.aybar/credentials.json, owner-only).")
                .padding(.top, 10)
        }
    }

    private func saveKey() {
        model.saveKey(keyField)
        keyField = ""
        Task {
            await model.refresh()
            await GatewayAccountsModel.shared.refreshAccounts()
        }
    }

    // MARK: - Plugins

    private var pluginsCard: some View {
        SettingsCard {
            SettingsRow(title: "Plugins", subtitle: "What the gateway reports. A change is saved to its config and applied at once.") {
                SettingsActionButton(
                    title: model.phase == .loading ? "Loading..." : "Refresh",
                    iconName: "arrow.clockwise",
                    style: .secondary,
                    isBusy: model.phase == .loading
                ) {
                    Task { await model.refresh() }
                }
                .disabled(model.phase == .loading)
                .accessibilityLabel("Refresh gateway plugins")
            }

            if case let .failed(error) = model.phase {
                SettingsRowDivider()
                message(GatewayPluginWords.error(error), tone: error == .noKey ? theme.textSecondary : theme.statusCritical)
            }

            if let list = model.list {
                if !list.pluginsEnabled {
                    SettingsRowDivider()
                    message("Plugin loading is off on the gateway (plugins.enabled: false), so no plugin runs whatever its switch says.", tone: theme.statusWarning)
                }
                if list.plugins.isEmpty {
                    SettingsRowDivider()
                    message("The gateway reports no plugins.", tone: theme.textSecondary)
                }
                ForEach(list.plugins) { plugin in
                    SettingsRowDivider()
                    pluginRow(plugin, in: list)
                }
            }

            if let error = model.switchError {
                SettingsRowDivider()
                message(GatewayPluginWords.error(error), tone: theme.statusCritical)
            }
        }
        .confirmationDialog(
            model.pendingOff.map(GatewayPluginWords.confirmTitle) ?? "",
            isPresented: Binding(get: { model.pendingOff != nil }, set: { if !$0 { model.pendingOff = nil } }),
            titleVisibility: .visible
        ) {
            Button("Switch off", role: .destructive) { Task { await model.confirmOff() } }
            Button("Cancel", role: .cancel) { model.pendingOff = nil }
        } message: {
            Text(GatewayPluginWords.confirmMessage)
        }
    }

    private func pluginRow(_ plugin: GatewayPlugin, in list: GatewayPluginList) -> some View {
        let required = model.isRequired(plugin)
        return VStack(alignment: .leading, spacing: 6) {
            SettingsRow(
                title: plugin.name,
                subtitle: GatewayPluginWords.status(plugin, in: list, isRequired: required)
            ) {
                SettingsSwitch(isOn: Binding(
                    get: { plugin.enabled },
                    set: { newValue in Task { await model.request(plugin, enabled: newValue) } }
                ))
                .disabled(!model.canSwitch(plugin))
                .accessibilityLabel("\(plugin.name) plugin")
            }
            if required {
                note(GatewayPluginWords.requiredNote)
            }
        }
    }

    // MARK: - Pieces

    private func prompt(_ text: String) -> Text {
        Text(text).foregroundStyle(theme.textTertiary)
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(theme.glassBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(theme.glassBorder, lineWidth: theme.cardBorderWidth)
            )
    }

    private func message(_ text: String, tone: Color) -> some View {
        Text(text)
            .font(theme.font(size: 11, weight: .medium))
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(theme.font(size: 10, weight: .medium))
            .foregroundStyle(theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
