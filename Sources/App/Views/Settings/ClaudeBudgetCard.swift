import SwiftUI
import Domain

/// The person's own ceiling on Claude's API cost. A budget belongs to the
/// account whose cost it judges (CANONICAL_MODEL §1), so it is on Claude's page.
struct ClaudeBudgetCard: View {
    @State private var settings = AppSettings.shared
    @State private var typed = ""

    var body: some View {
        SettingsGroup {
            SettingsToggle(.apiBudget, subtitle: "Warns when the cost of a Claude API account comes close. A subscription has no cost to judge.",
                           isOn: $settings.claudeApiBudgetEnabled)
            if settings.claudeApiBudgetEnabled {
                SettingsRow(title: "Monthly budget", subtitle: "In US dollars.") {
                    SettingsTextField(placeholder: "10.00", text: $typed, isMono: true, height: 24, label: "Monthly budget in US dollars")
                        .frame(width: 80)
                        .onChange(of: typed) { if let value = Decimal(string: typed) { settings.claudeApiBudget = value } }
                }
            }
        }
        .onAppear { if settings.claudeApiBudget > 0 { typed = String(describing: settings.claudeApiBudget) } }
    }
}
