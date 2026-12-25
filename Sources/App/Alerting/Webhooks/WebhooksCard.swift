import SwiftUI
import Domain

/// *Webhooks* in Webhooks and iPhone (design-concept/webhooks): the person's
/// URLs, each with what it sends, its last delivery and its switch, and the
/// form that adds or edits one. It renders `Webhooks` and tells it; the domain
/// refuses, sends and remembers.
struct WebhooksCard: View {
    /// The providers the scope picker offers, in the pane's order.
    let providers: [Provider]

    @Environment(Webhooks.self) private var webhooks
    @Environment(QuotaAlerts.self) private var quotaAlerts
    @Environment(RecapAlerts.self) private var recapAlerts: RecapAlerts?
    @Environment(\.appTheme) private var theme

    /// The form, while the person adds or edits a webhook.
    @State private var form: WebhookForm.Draft?

    private var names: [String: String] {
        Dictionary(providers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private var failed: [Webhook] {
        webhooks.list.filter { if case .failed = $0.delivery { true } else { false } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 12) {
                SettingsGroupTitle(title: WebhookWords.title, subtitle: WebhookWords.subtitle)
                Spacer(minLength: 0)
                AyButton(WebhookWords.add, height: 24) { form = .adding }
                    .disabled(form == .adding)
            }

            if webhooks.list.isEmpty {
                if form == nil {
                    SettingsCard { SettingsNote(WebhookWords.empty) }
                }
            } else {
                table
                if webhooks.urlsAreOutsideKeychain {
                    SettingsNote(WebhookWords.listOutsideKeychain, tone: .warning)
                }
                if webhooks.wantsRecaps(), let waits = WebhookWords.recapWaits(for: recapAlerts?.waitingFor ?? [], names: names) {
                    SettingsNote(waits, tone: .warning)
                }
                ForEach(failed) { webhook in
                    if case .failed(let failure, _) = webhook.delivery {
                        SettingsNote("\(webhook.name): \(WebhookWords.failure(failure))", tone: .error)
                    }
                }
            }

            if let draft = form {
                WebhookForm(draft: draft, providers: providers, quotaAlertPercents: quotaAlerts.percents) { form = nil }
                    .id(draft.id)
            }
        }
        .settingsItem(.webhooks)
    }

    private var table: some View {
        SettingsTable(columns: [.init(title: "Where", share: 0.25), .init(title: "Events", share: 0.24),
                                .init(title: "Last delivery", share: 0.19), .init(title: "", share: 0.32)],
                      rows: webhooks.list, hasControls: true) { webhook, column in
            Group {
                switch column {
                case 0:
                    VStack(alignment: .leading, spacing: 1) {
                        Text(webhook.name).ayFont(12, .medium).lineLimit(1).truncationMode(.middle)
                        Text(webhook.host).ayNumber(10.5).foregroundStyle(theme.textTertiary).lineLimit(1).truncationMode(.middle)
                    }
                    .help(webhook.host)
                case 1:
                    VStack(alignment: .leading, spacing: 1) {
                        Text(WebhookWords.sends(webhook.sends))
                        Text("\(WebhookWords.channel(webhook.channel)), \(WebhookWords.scope(webhook.scope, names: names).lowercasedFirst)")
                            .ayFont(11).foregroundStyle(theme.textTertiary)
                    }
                case 2:
                    WindowFrameTicker(interval: 30) { date in
                        Text(WebhookWords.delivery(webhook.delivery, now: date)).foregroundStyle(color(of: webhook.delivery))
                    }
                default:
                    HStack(spacing: 6) {
                        AyButton(WebhookWords.sendTest, height: 22, isBusy: webhook.delivery == .sending) {
                            Task { await webhooks.sendTest(webhook.id) }
                        }
                        .accessibilityLabel("Send a test to \(webhook.name)")
                        AyButton(WebhookWords.edit, height: 22) { form = .editing(webhook) }
                            .accessibilityLabel("Edit \(webhook.name)")
                        AySwitch(webhook.name, isOn: Binding(get: { webhook.isOn }, set: { webhooks.turn(webhook.id, on: $0) }))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .opacity(webhook.isOn || column == 3 ? 1 : 0.55)
        }
    }

    private func color(of delivery: WebhookDelivery) -> Color {
        switch delivery {
        case .neverSent, .sending: theme.textTertiary
        case .sent: theme.textSecondary
        case .failed: theme.errorColor
        }
    }
}

private extension String {
    /// *Every login* in the middle of a line; a provider keeps its capital.
    var lowercasedFirst: String { hasPrefix("Every ") ? "every " + dropFirst(6) : self }
}
