import SwiftUI
import Domain

/// *Add Webhook* · *Edit #ai-quota*: the URL, a name, the channel, who it is
/// for and what it sends. The URL is never shown again once kept — editing
/// leaves it as it is unless a new one is pasted. `Webhooks` refuses what it
/// won't keep; the form prints the refusal where it belongs.
struct WebhookForm: View {
    /// What the form is for.
    enum Draft: Equatable {
        case adding
        case editing(Webhook)

        var id: String {
            switch self {
            case .adding: "adding"
            case .editing(let webhook): webhook.id
            }
        }
    }

    let draft: Draft
    let providers: [Provider]
    let quotaAlertPercents: [Int]
    let close: () -> Void

    @Environment(Webhooks.self) private var webhooks
    @Environment(\.appTheme) private var theme

    @State private var url = ""
    @State private var name = ""
    @State private var channel = WebhookChannel.slack
    @State private var scope = Webhook.Scope.everyLogin
    @State private var quotaAlerts = true
    @State private var statusAlerts = false
    @State private var recap = false
    @State private var signedOutAlerts = false
    @State private var refusal: Webhooks.Refusal?

    init(draft: Draft, providers: [Provider], quotaAlertPercents: [Int], close: @escaping () -> Void) {
        self.draft = draft
        self.providers = providers
        self.quotaAlertPercents = quotaAlertPercents
        self.close = close
        if case .editing(let webhook) = draft {
            _name = State(initialValue: webhook.name)
            _channel = State(initialValue: webhook.channel)
            _scope = State(initialValue: webhook.scope)
            _quotaAlerts = State(initialValue: webhook.sends.quotaAlerts)
            _statusAlerts = State(initialValue: webhook.sends.statusAlerts)
            _recap = State(initialValue: webhook.sends.recap)
            _signedOutAlerts = State(initialValue: webhook.sends.signedOutAlerts)
        }
    }

    private var editing: Webhook? {
        if case .editing(let webhook) = draft { webhook } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editing.map { WebhookWords.editTitle($0.name) } ?? WebhookWords.add)
                .ayFont(13, .semibold)
                .foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)

            field(WebhookWords.urlLabel) {
                SettingsTextField(placeholder: editing == nil ? WebhookWords.urlPlaceholder : WebhookWords.urlUnchanged,
                                  text: $url, isMono: true, label: WebhookWords.urlLabel)
                    .onChange(of: url) { if case .address = refusal { refusal = nil } }
                if case .address = refusal, let refusal {
                    SettingsNote(WebhookWords.refusal(refusal), tone: .error)
                }
                SettingsNote(webhooks.urlsAreOutsideKeychain ? WebhookWords.outsideKeychain : WebhookWords.inKeychain,
                             tone: webhooks.urlsAreOutsideKeychain ? .warning : .quiet)
            }

            HStack(alignment: .top, spacing: 12) {
                field(WebhookWords.nameLabel) {
                    SettingsTextField(placeholder: WebhookWords.namePlaceholder, text: $name, label: WebhookWords.nameLabel)
                }
                field(WebhookWords.scopeLabel) {
                    SettingsPicker(label: WebhookWords.scopeLabel, selection: $scope,
                                   options: [.everyLogin] + providers.map { .provider($0.id) }, height: 28) {
                        WebhookWords.scope($0, names: names)
                    }
                }
                field(WebhookWords.channelLabel) {
                    AySegmentedControl(options: WebhookChannel.allCases, label: WebhookWords.channel, selection: $channel,
                                       isOnCard: true, fontSize: 12)
                        .fixedSize()
                        .accessibilityLabel(WebhookWords.channelLabel)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SettingsFieldLabel(text: WebhookWords.sendsLabel)
                check(WebhookWords.quotaAlerts, WebhookWords.quotaAlertsHint(quotaAlertPercents), $quotaAlerts)
                check(WebhookWords.statusAlerts, WebhookWords.statusAlertsHint, $statusAlerts)
                check(WebhookWords.recap, WebhookWords.recapHint, $recap)
                check(WebhookWords.signedOutAlerts, WebhookWords.signedOutAlertsHint, $signedOutAlerts)
                if refusal == .sendsNothing, let refusal {
                    SettingsNote(WebhookWords.refusal(refusal), tone: .error)
                }
            }

            HStack(spacing: 8) {
                AyButton(editing == nil ? WebhookWords.add : WebhookWords.save, kind: .main, height: 24, action: save)
                AyButton(WebhookWords.cancel, height: 24, action: close)
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 0)
                if let editing {
                    AyButton(WebhookWords.remove, kind: .destructive, height: 24) {
                        webhooks.remove(editing.id)
                        close()
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ayCard(radius: AySize.settingsCardRadius, border: theme.accentPrimary)
    }

    private var names: [String: String] {
        Dictionary(providers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private func save() {
        let sends = Webhook.Sends(quotaAlerts: quotaAlerts, statusAlerts: statusAlerts, recap: recap,
                                  signedOutAlerts: signedOutAlerts)
        do {
            if let editing {
                try webhooks.edit(editing.id, url: url.isEmpty ? nil : url, name: name, channel: channel,
                                  scope: scope, sends: sends)
            } else {
                try webhooks.add(url: url, name: name, channel: channel, scope: scope, sends: sends)
            }
            close()
        } catch {
            refusal = error
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            SettingsFieldLabel(text: label)
            content()
        }
    }

    private func check(_ title: String, _ hint: String, _ isOn: Binding<Bool>) -> some View {
        SettingsCheck(title: title, hint: hint, isOn: isOn)
    }
}

/// A tick box with its words and a hint below them, for a form that saves
/// everything at once.
struct SettingsCheck: View {
    let title: String
    var hint: String?
    @Binding var isOn: Bool

    @Environment(\.appTheme) private var theme

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(isOn ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.well))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(isOn ? .clear : theme.glassBorder, lineWidth: 1))
                    .overlay {
                        if isOn {
                            Image(systemName: "checkmark").ayFont(9, .bold).foregroundStyle(theme.textOnAccent)
                        }
                    }
                    .frame(width: 15, height: 15)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).ayFont(12, .medium).foregroundStyle(theme.textPrimary)
                    if let hint {
                        Text(hint)
                            .ayFont(11)
                            .foregroundStyle(theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .ayButtonStyle(radius: 4)
        .accessibilityRepresentation { Toggle(title, isOn: $isOn) }
    }
}
