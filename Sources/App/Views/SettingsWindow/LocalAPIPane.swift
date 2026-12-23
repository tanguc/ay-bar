import AppKit
import SwiftUI
import Domain
import Infrastructure

/// Local API: the one switch for the read-only server on this Mac, what it
/// answers, how to add it to Claude Code, and the status file. The switch
/// saves `api.enabled` and posts `.localAPISettingsChanged`, so the app starts
/// or stops the server the way it does the hook server.
struct LocalAPIPane: View {
    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared

    @State private var isOn = AppSettings.shared.localAPI.isLocalAPIEnabled()
    /// The port the server answers on: the port file's word (the server wrote
    /// the real number there), or the default before it ever ran.
    @State private var port = PortFile.localAPI.read() ?? Int(LocalAPIServer.defaultPort)

    private var baseURL: String { "http://127.0.0.1:\(port)" }
    private var mcpCommand: String { "claude mcp add --transport http ay-bar \(baseURL)/mcp" }

    var body: some View {
        SettingsPane(title: "Local API", subtitle: "Read ay-bar from scripts, status lines and agents.") {
            SettingsGroup("HTTP") {
                SettingsToggle(.apiServer, subtitle: "Listens on this Mac only, and only answers questions: it can't change anything.",
                               isOn: Binding(get: { isOn }, set: { apply($0) }))
                SettingsRow(.apiAddress, subtitle: isOn ? nil : "Answers once the server is on.") {
                    Text("127.0.0.1:\(String(port))").ayNumber(12).foregroundStyle(theme.textSecondary).textSelection(.enabled)
                    SettingsCopyButton(label: "Copy the address") { baseURL }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: SettingsItem.apiEndpoints.title)
                SettingsTable(columns: [.init(title: "Method", share: 0.16), .init(title: "Path", share: 0.36),
                                        .init(title: "Returns", share: 0.48)],
                              rows: Endpoint.all) { endpoint, column in
                    switch column {
                    case 0: Text("GET").ayNumber(11.5).foregroundStyle(theme.accentPrimary)
                    case 1: Text(endpoint.path).ayNumber(11.5).textSelection(.enabled)
                    default: Text(endpoint.returns)
                    }
                }
            }
            .settingsItem(.apiEndpoints)

            SettingsGroup("MCP", subtitle: "The same server speaks MCP at /mcp.") {
                SettingsRow(.mcp, subtitle: isOn ? "Lets Claude Code read your quotas before it picks a model."
                                                 : "Turn on the server first. It lets Claude Code read your quotas.") {
                    SettingsCopyButton(label: "Copy the command") { mcpCommand }
                }
                SettingsCode(text: mcpCommand)
            }

            SettingsGroup("File") {
                SettingsRow(.statusFile, subtitle: MacHardware.hasTouchBar
                    ? "Updated after each refresh, for scripts and status lines. The same switch as the Touch Bar's, in General."
                    : "Updated after each refresh, for scripts and status lines.") {
                    Text("~/.aybar/status.json").ayNumber(12).foregroundStyle(theme.textSecondary).textSelection(.enabled)
                    AyButton("Reveal", height: 24) {
                        NSWorkspace.shared.activateFileViewerSelecting([StatusExportDriver.defaultFileURL])
                    }
                    .accessibilityLabel("Reveal status.json in the Finder")
                    AySwitch(SettingsItem.statusFile.title, isOn: $settings.touchBarEnabled)
                }
            }
        }
        // the server says its socket is ready: the file now names the port
        // that answers, default or moved
        .onReceive(NotificationCenter.default.publisher(for: .localAPIPortChanged).receive(on: DispatchQueue.main)) { _ in
            port = PortFile.localAPI.read() ?? port
        }
    }

    private func apply(_ wanted: Bool) {
        guard wanted != isOn else { return }
        isOn = wanted
        settings.localAPI.setLocalAPIEnabled(wanted)
        NotificationCenter.default.post(name: .localAPISettingsChanged, object: nil, userInfo: ["enabled": wanted])
    }

    /// The routes of `LocalAPIRouter`, in a person's words.
    struct Endpoint: Identifiable {
        let path: String
        let returns: String
        var id: String { path }

        static let all = [
            Endpoint(path: "/status", returns: "Every provider's status and its tightest quota"),
            Endpoint(path: "/providers", returns: "Every account and all of its quotas"),
            Endpoint(path: "/forecast", returns: "When each quota runs out at its pace"),
            Endpoint(path: "/usage/days?n=30", returns: "Tokens and cost, day by day"),
        ]
    }
}
