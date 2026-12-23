import SwiftUI
import Domain

/// The address of a web page shown as a card on the provider's page.
struct CustomCardURLField: View {
    let providerId: String

    @State private var settings = AppSettings.shared
    @State private var address = ""

    var body: some View {
        SettingsRow(.customCard, subtitle: "A web page shown as a card on its page in the popover.") {
            HStack(spacing: 6) {
                SettingsTextField(placeholder: "https://example.com", text: $address, height: 24, label: "Address of the web card")
                    .frame(width: 180)
                if !address.isEmpty {
                    AyIconButton(icon: "xmark", label: "Remove the web card") { address = "" }
                }
            }
        }
        .onAppear { address = settings.provider.customCardURL(forProvider: providerId) ?? "" }
        .onChange(of: address) {
            let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
            settings.provider.setCustomCardURL(trimmed.isEmpty ? nil : trimmed, forProvider: providerId)
        }
    }
}
