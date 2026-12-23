import SwiftUI
import AppKit
import DataSources
import Domain
import Providers

/// Where a provider's numbers come from (#352): the data sources to pick from,
/// where the key is looked for, the fallback, and a test. All of it is read
/// from the definition, so a provider needs no card of its own.
struct DataSourceSection: View {
    let provider: Provider
    let monitor: QuotaMonitor

    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared

    @State private var kind: String
    @State private var fallbackOn: Bool
    @State private var testResult: String?
    @State private var testFailed = false
    @State private var isTesting = false
    @State private var cliPath: String
    @State private var cliPathError: String?

    init(provider: Provider, monitor: QuotaMonitor) {
        self.provider = provider
        self.monitor = monitor
        let kind = provider.configuration.activeKind
        _kind = State(initialValue: kind)
        _fallbackOn = State(initialValue: provider.configuration.isFallbackEnabled(from: kind))
        _cliPath = State(initialValue: provider.configuration.cliPath ?? "")
    }

    private var text: DataSourceSectionText { DataSourceSectionText(definition: provider.configuration.definitionAsRun) }

    var body: some View {
        SettingsGroup(SettingsItem.dataSource.title, subtitle: text.subtitle) {
            AyTag(text: text.origin, fill: theme.raised, words: theme.textSecondary)
        } content: {
            choice.settingsItem(.dataSource)
            if let lookupOrder = text.lookupOrder(for: kind) { keyLookup(lookupOrder) }
            if let fallback = text.fallback(for: kind) { fallbackRow(fallback) }
            if let location = text.cliLocation { cliLocationRow(location) }
            testConnection
        }
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsPills(options: text.choices.map(\.kind), label: { kind in text.choices.first { $0.kind == kind }?.label ?? kind },
                          isSelected: { $0 == kind }) { picked in
                guard picked != kind else { return }
                kind = picked
                pick(picked)
            }
            if let summary = text.choices.first(where: { $0.kind == kind })?.summary { SettingsNote(summary.replacingOccurrences(of: "`", with: "")) }
            if let note = text.note(for: kind) { SettingsNote(note) }
            if let cacheNote = text.cacheNote(for: kind) { SettingsNote(cacheNote) }
            if let gatewayNote { SettingsNote(gatewayNote) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsRowPadding()
    }

    /// The accounts this choice isn't about
    private var gatewayNote: String? {
        guard kind != ProviderDefinition.Accounts.gatewayDataSource, provider.accounts.hasFoundAtGateway else { return nil }
        return "Accounts found on ay-gateway are read there."
    }

    /// Saved when the person presses Return or picks a file.
    private func cliLocationRow(_ location: (placeholder: String, help: String)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsFieldLabel(text: SettingsItem.cliLocation.title)
            HStack(spacing: 6) {
                SettingsTextField(placeholder: location.placeholder, text: $cliPath, isMono: true, label: SettingsItem.cliLocation.title)
                    .onSubmit { saveCLIPath() }
                AyButton("Choose", height: 28) { chooseCLI() }
                    .accessibilityLabel("Choose the program")
                if provider.configuration.cliPath != nil {
                    AyButton("Reset", height: 28) { cliPath = ""; saveCLIPath() }
                        .accessibilityLabel("Reset the CLI location")
                }
            }
            SettingsNote(cliPathError ?? location.help, tone: cliPathError == nil ? .quiet : .warning)
        }
        .settingsRowPadding()
        .settingsItem(.cliLocation)
    }

    private func saveCLIPath() {
        do {
            try provider.configuration.setCLIPath(cliPath)
            cliPathError = nil
            cliPath = provider.configuration.cliPath ?? ""
        } catch {
            cliPathError = error.localizedDescription
        }
    }

    private func chooseCLI() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.showsHiddenFiles = true
        panel.treatsFilePackagesAsDirectories = true
        panel.prompt = "Use"
        panel.message = "Choose the \(provider.definition.cli ?? provider.name) program."
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            cliPath = url.path
            saveCLIPath()
        }
    }

    private func keyLookup(_ order: String) -> some View {
        let found = provider.hasKey(for: kind)
        return VStack(alignment: .leading, spacing: 4) {
            SettingsFieldLabel(text: "Where its key is looked for")
            Text(order).ayNumber(11.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            SettingsNote(found ? "Key found" : "No key found", tone: found ? .good : .warning)
            if !found, let hint = text.keyHint(for: kind) { SettingsNote(hint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsRowPadding()
    }

    @ViewBuilder
    private func fallbackRow(_ sentence: String) -> some View {
        if text.fallbackIsSwitchable(for: kind) {
            SettingsRow(title: "Fallback", subtitle: sentence) {
                AySwitch(sentence, isOn: Binding(get: { fallbackOn }, set: { isOn in
                    fallbackOn = isOn
                    provider.configuration.setFallbackEnabled(isOn, from: kind)
                }))
            }
        } else {
            SettingsNote(sentence).settingsRowPadding()
        }
    }

    private var testConnection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(.testConnection, subtitle: "Asks once and says what came back.") {
                AyButton("Test", height: 24, isBusy: isTesting, busyTitle: "Testing") {
                    isTesting = true
                    testResult = nil
                    Task {
                        let result = await provider.testConnection()
                        testResult = DataSourceSectionText.testResult(result)
                        if case .failure = result { testFailed = true } else { testFailed = false }
                        isTesting = false
                    }
                }
                .accessibilityLabel("Test the connection")
            }
            if let testResult {
                SettingsNote(testResult, tone: testFailed ? .error : .good)
                    .padding(.horizontal, AySize.rowPadding.width)
                    .padding(.bottom, AySize.rowPadding.height)
            }
        }
    }

    // MARK: - Picking

    /// Saves the choice for every login. A cached data source caps the
    /// background interval at its TTL, leaving "Off" alone (#204). Refreshes
    /// only when the new source needs no explicit check first — picking is not
    /// intent to start a CLI that may open a login on its own (#216).
    private func pick(_ newKind: String) {
        guard provider.configuration.use(newKind) else { return }
        fallbackOn = provider.configuration.isFallbackEnabled(from: newKind)
        testResult = nil
        if let ttl = provider.definition.dataSource(newKind)?.cache?.ttl,
           let seconds = settings.refreshInterval.seconds, Double(seconds) < ttl {
            settings.refreshInterval = RefreshInterval.allCases
                .first { ($0.seconds).map { Double($0) >= ttl } ?? false } ?? settings.refreshInterval
        }
        guard provider.definition.dataSource(newKind)?.verifyBeforeBackground != true else { return }
        Task {
            for account in provider.accounts where !account.isPaused {
                await monitor.refresh(providerId: account.id)
            }
        }
    }
}
