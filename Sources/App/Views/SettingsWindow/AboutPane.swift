import AppKit
import SwiftUI
import Domain
import Infrastructure

/// About: the version, the rest of the ay suite as the gateway reports it,
/// and what helps with a bug report.
struct AboutPane: View {
    let monitor: QuotaMonitor

    private static let project = URL(string: "https://github.com/tanguc/ay-bar")!
    private static let notice = URL(string: "https://github.com/tanguc/ay-bar/blob/main/NOTICE")!

    @Environment(\.appTheme) private var theme
    private let gateway = GatewayPluginsModel.shared

    private var version: String { UpdateStatus.installedVersion }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1" }

    var body: some View {
        SettingsPane(title: "About", subtitle: "Version and the rest of the ay suite.") {
            HStack(spacing: 14) {
                Image("AppLogo")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ay-bar").ayFont(17, .semibold).foregroundStyle(theme.textPrimary)
                    Text("Version \(version), build \(build)")
                        .ayFont(12.5)
                        .foregroundStyle(theme.textSecondary)
                        .textSelection(.enabled)
                    Text("Usage, quotas, resets and cost for your AI subscriptions.").ayFont(12.5).foregroundStyle(theme.textTertiary)
                }
            }
            .settingsItem(.version)

            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: "Part of the ay suite")
                HStack(alignment: .top, spacing: 10) {
                    ForEach(AySuite.parts(phase: gateway.phase, list: gateway.list, address: gateway.gatewayAddress), content: suiteCard)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .settingsItem(.suite)

            SettingsGroup {
                SettingsRow(.diagnostics, subtitle: "Versions, settings and the last 200 log lines, with emails masked.") {
                    SettingsCopyButton(label: "Copy diagnostics") {
                        Diagnostics.text(settings: .shared, monitor: monitor, log: LogLine.parse(LogLine.tail(of: AppLog.logFileURL)),
                                         version: version, build: build)
                    }
                }
                SettingsRow(.licenses, subtitle: "Open source parts used in ay-bar.") {
                    AyButton("Show", height: 24) { NSWorkspace.shared.open(Self.notice) }.accessibilityLabel("Show the licenses")
                }
                SettingsRow(.project, subtitle: "Source, issues and releases.") {
                    AyButton("Open", height: 24) { NSWorkspace.shared.open(Self.project) }.accessibilityLabel("Open the project on GitHub")
                }
            }
        }
        // asked once: without a key, or with one the gateway refused, the model asks nothing
        .task { if gateway.phase == .idle { await gateway.refresh() } }
    }

    private func suiteCard(_ part: AySuite) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(part.name).ayNumber(13, .semibold).foregroundStyle(theme.textPrimary)
            Text(part.about).ayFont(11.5).foregroundStyle(theme.textTertiary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                AyDot(color: part.isRunning ? theme.dotHealthy : theme.textTertiary, size: 6)
                Text(part.state).ayFont(12).foregroundStyle(theme.textPrimary)
            }
            if let detail = part.detail {
                Text(detail).ayNumber(11).foregroundStyle(theme.textSecondary).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ayCard(radius: AySize.settingsCardRadius)
        .accessibilityElement(children: .combine)
    }
}

/// ay-gateway and its two plugins that are apps of the suite, in the state the
/// gateway gives.
struct AySuite: Identifiable, Equatable {
    let name: String
    let about: String
    let state: String
    let isRunning: Bool
    let detail: String?
    var id: String { name }

    static func parts(phase: GatewayPluginsModel.Phase, list: GatewayPluginList?, address: String) -> [AySuite] {
        let gateway = "One local endpoint for every AI provider."
        let answered = phase == .loaded || (phase == .loading && list != nil)
        let state = switch phase {
        case .loaded: "Running"
        case .idle, .loading: list == nil ? "Asking" : "Running"
        case .failed(.noKey): "Not connected"
        case .failed(.unreachable): "Not answering"
        case .failed: "Refused"
        }
        let hasKey = phase != .failed(.noKey)
        let detail: String? = !hasKey ? "Add its key in Gateway" : address
        return [
            AySuite(name: "ay-gateway", about: gateway, state: state, isRunning: answered, detail: detail),
            plugin("ay-logbook", id: "archive", about: "An archive of every request.", in: answered ? list : nil, hasKey: hasKey),
            plugin("ay-bulkhead", id: "account-scope", about: "Keeps sets of accounts apart.", in: answered ? list : nil, hasKey: hasKey),
        ]
    }

    private static func plugin(_ name: String, id: String, about: String, in list: GatewayPluginList?, hasKey: Bool) -> AySuite {
        guard let list else {
            return AySuite(name: name, about: about, state: hasKey ? "Unknown" : "Add the gateway key to see this", isRunning: false, detail: nil)
        }
        guard let plugin = list.plugins.first(where: { $0.id == id }) else {
            return AySuite(name: name, about: about, state: "Not installed", isRunning: false, detail: nil)
        }
        let isRunning = plugin.state == .on
        return AySuite(name: name, about: about, state: isRunning ? "Running" : plugin.state == .off ? "Off" : "Not loaded",
                       isRunning: isRunning, detail: plugin.version.map { "Version \($0)" })
    }
}
