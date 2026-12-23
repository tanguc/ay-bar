import AppKit
import SwiftUI
import Domain
import Infrastructure
import Providers

/// A provider someone made: *Export…* it to share (the file names its key,
/// never holds it), or *Delete* it — its definition file and saved key go, and
/// it leaves the lineup. Built-ins can only be disabled.
struct CustomProviderCard: View {
    let provider: Provider
    let monitor: QuotaMonitor
    let onDeleted: () -> Void

    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(.customProvider, subtitle: "The exported file names its key and never holds it. Deleting forgets the key.") {
                HStack(spacing: 8) {
                    AyButton("Export", height: 24, action: export)
                    AyButton("Delete", kind: .destructive, height: 24) { confirming = true }
                }
            }
            if let error { SettingsNote(error, tone: .error).settingsRowPadding() }
        }
        .confirmationDialog("Delete \(provider.name)?", isPresented: $confirming) {
            Button("Delete", role: .destructive, action: delete)
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(provider.name).aybar-provider.json"
        panel.allowedContentTypes = [.json]
        panel.begin { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                try provider.definition.exported().write(to: url, options: .atomic)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func delete() {
        do {
            try monitor.providers.remove(provider.id)
        } catch {
            self.error = error.localizedDescription
            return
        }
        onDeleted()
    }
}
