import AppKit
import SwiftUI
import Domain
import Infrastructure

/// DeepSeek's key and environment variable, for its default account. It has a
/// single endpoint, so there is no region to pick.
struct DeepSeekConfigCard: View {
    let monitor: QuotaMonitor

    @State private var settings = AppSettings.shared

    @State private var deepSeekApiKeyInput: String = ""
    @State private var deepSeekAuthEnvVarInput: String = ""
    @State private var hasStoredDeepSeekApiKey: Bool = false
    @State private var isTestingDeepSeek = false
    @State private var deepSeekTestResult: String?

    private static let keysPage = URL(string: "https://platform.deepseek.com/api_keys")!

    var body: some View {
        SettingsGroup("Settings", subtitle: "The environment variable is read first, then the key saved here.") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    SettingsFieldLabel(text: "API key")
                    SettingsSecretField(placeholder: hasStoredDeepSeekApiKey ? "Saved. Type to replace it" : "sk-...",
                                        text: $deepSeekApiKeyInput, label: "API key") { test() }
                }
                VStack(alignment: .leading, spacing: 5) {
                    SettingsFieldLabel(text: "Environment variable")
                    SettingsTextField(placeholder: "DEEPSEEK_API_KEY", text: $deepSeekAuthEnvVarInput, isMono: true,
                                      label: "Environment variable")
                        .onChange(of: deepSeekAuthEnvVarInput) { _, name in settings.deepseek.setDeepSeekAuthEnvVar(name) }
                }
                if let result = deepSeekTestResult {
                    SettingsNote(result, tone: result.hasPrefix("Success") ? .good : .error)
                }
                HStack(spacing: 8) {
                    AyButton("Save and test", kind: .main, height: 24, isBusy: isTestingDeepSeek, busyTitle: "Testing", action: test)
                    AyButton("Get a key", icon: "arrow.up.right", height: 24) { NSWorkspace.shared.open(Self.keysPage) }
                    Spacer(minLength: 0)
                    if hasStoredDeepSeekApiKey {
                        AyButton("Remove key", kind: .destructive, height: 24) {
                            settings.deepseek.deleteDeepSeekApiKey()
                            hasStoredDeepSeekApiKey = settings.deepseek.hasDeepSeekApiKey()
                            deepSeekApiKeyInput = ""
                            deepSeekTestResult = hasStoredDeepSeekApiKey ? "Failed: ay-bar could not remove the API key securely." : nil
                        }
                    }
                }
            }
            .settingsRowPadding()
        }
        .settingsItem(.providerForm)
        .onAppear {
            deepSeekAuthEnvVarInput = settings.deepseek.deepseekAuthEnvVar()
            hasStoredDeepSeekApiKey = settings.deepseek.hasDeepSeekApiKey()
        }
    }

    private func test() {
        Task { await testDeepSeekConnection() }
    }

    // MARK: - Actions

    private func testDeepSeekConnection() async {
        isTestingDeepSeek = true
        deepSeekTestResult = nil
        defer { isTestingDeepSeek = false }

        settings.deepseek.setDeepSeekAuthEnvVar(deepSeekAuthEnvVarInput)
        let apiKey = deepSeekApiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !apiKey.isEmpty {
            AppLog.credentials.info("Saving DeepSeek API key for connection test")
            settings.deepseek.saveDeepSeekApiKey(apiKey)
            guard settings.deepseek.getDeepSeekApiKey() == apiKey else {
                deepSeekTestResult = "Failed: ay-bar could not save the API key securely."
                return
            }
            hasStoredDeepSeekApiKey = true
            deepSeekApiKeyInput = ""
        }

        guard let provider = monitor.providers.provider(id: "deepseek") else {
            deepSeekTestResult = "Failed: DeepSeek provider is not registered"
            return
        }

        guard await provider.isAvailable(provider.defaultAccount) else {
            deepSeekTestResult = "Failed: No API key found"
            return
        }

        AppLog.credentials.info("Testing DeepSeek connection via provider refresh")
        do {
            _ = try await provider.refresh(provider.defaultAccount)
            AppLog.credentials.info("DeepSeek connection test succeeded")
            deepSeekTestResult = "Success: Connection verified"
        } catch UsageError.authenticationRequired {
            let message = "DeepSeek rejected the API key. New keys may take a moment to activate."
            AppLog.credentials.error("DeepSeek connection test failed: \(message)")
            deepSeekTestResult = "Failed: \(message)"
        } catch {
            AppLog.credentials.error("DeepSeek connection test failed: \(error.localizedDescription)")
            deepSeekTestResult = "Failed: \(error.localizedDescription)"
        }
    }
}
