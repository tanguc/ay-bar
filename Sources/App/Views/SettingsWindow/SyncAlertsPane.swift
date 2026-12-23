import SwiftUI
import Domain
import Infrastructure

/// Webhooks and iPhone: where else the alerts go, a webhook or a linked iPhone.
struct SyncAlertsPane: View {
    let monitor: QuotaMonitor
    let notifyDriver: NotifyPublishDriver

    var body: some View {
        SettingsPane(title: "Webhooks and iPhone", subtitle: "Send events to other tools and to your iPhone.") {
            WebhooksCard(providers: monitor.providers.all)
            PhoneCards(monitor: monitor, driver: notifyDriver)
        }
    }
}
