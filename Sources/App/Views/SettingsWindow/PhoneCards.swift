import SwiftUI
import Domain
import Infrastructure

/// iPhone: publishing quota state to a phone through the Notify! app.
///
/// Two cards, in the order the feature has to be set up. The second is
/// disabled until a link is saved: everything in it sends something to
/// Notify! or decides what gets sent.
///
/// A saved ID narrows the second card, one control at a time. Notify! hands
/// out ids for groups, Macs and browsers as well as for phones, and the three
/// surfaces answer to that separately, so each switch is disabled by its own
/// rule and carries its own sentence. Saving such an ID is still allowed: it is
/// a real ID, and *Check the device* stays live for every kind because it
/// checks the credentials rather than the surfaces.
struct PhoneCards: View {
    let monitor: QuotaMonitor

    /// The app's publisher. Every write to the linked device goes through it,
    /// the button here included: two publishers racing to start a tile is how
    /// a phone ends up with two of them.
    let driver: NotifyPublishDriver

    @State private var settings = AppSettings.shared

    /// The two credentials, held only while the person types them. Once saved
    /// the token never comes back into the field.
    @State private var deviceIdField: String = ""
    @State private var tokenField: String = ""

    /// What is on file, read in `onAppear` and again after every change made
    /// here. Asking the repository from `body` would reach into the Keychain
    /// on every re-render.
    @State private var linkedDeviceId: String = ""
    @State private var hasDeviceToken: Bool = false
    @State private var tokenIsInKeychain: Bool = false

    @State private var isVerifying: Bool = false
    @State private var verifyOutcome: NotifyActionOutcome?

    @State private var isPublishing: Bool = false
    @State private var publishOutcome: NotifyActionOutcome?

    var body: some View {
        linkCard
            .onAppear { refreshLinkState() }
        publishCard
    }

    // MARK: - The link

    private var linkCard: some View {
        SettingsGroup("iPhone", subtitle: "Your quotas on the Lock Screen and the Home Screen, through the Notify! app.") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        SettingsFieldLabel(text: "Device ID")
                        SettingsTextField(placeholder: "ABC12345", text: $deviceIdField, isMono: true, label: "Device ID")
                            .onChange(of: deviceIdField) { _, _ in absorbPastedPair() }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        SettingsFieldLabel(text: hasDeviceToken ? "Token, saved" : "Token")
                        SettingsSecretField(placeholder: "Your device token", text: $tokenField, label: "token", onSubmit: saveLink)
                    }
                }
                linkStatus
                if hasDeviceToken, !tokenIsInKeychain {
                    // "saved" would read as "in the Keychain", so where it went is said
                    SettingsNote("Kept in ay-bar's own credentials file: the Keychain refuses builds that are not signed with a developer identity.")
                }
                HStack(spacing: 8) {
                    AyButton("Save link", kind: .main, height: 24, action: saveLink)
                        .disabled(pendingLink == nil)
                    AyButton("Check the device", height: 24, isBusy: isVerifying, busyTitle: "Checking") {
                        Task { await verifyDevice() }
                    }
                    .disabled(!isLinked)
                    .help("Notify! allows only a few checks a minute, so it runs when you press it and never on its own.")
                    Spacer(minLength: 0)
                    if isLinked {
                        AyButton("Remove link", kind: .destructive, height: 24, action: removeLink)
                    }
                }
                if let verifyOutcome { verifyOutcome.note }
            }
            .settingsRowPadding()
            .settingsItem(.phoneLink)
        }
    }

    /// Splits a whole notification URL across both fields when one is pasted
    /// into the id field.
    ///
    /// The pane asks for the two values separately, which is what the Notify!
    /// app shows and what the gateway actually wants. But the app also offers a
    /// ready made notification URL with both values in it, and someone who
    /// copies that will paste it into the first field they see. Rejecting it
    /// with "that is not a device ID" would be technically true and useless,
    /// when the id and the token are both right there in the text.
    ///
    /// Only runs on text that cannot be a bare id, so a normal id typed by hand
    /// is never touched, and the rewrite it performs leaves nothing splittable
    /// behind, so the change it triggers on this field ends there.
    private func absorbPastedPair() {
        let text = deviceIdField
        guard text.contains(where: { $0 == "/" || $0 == "?" || $0 == ":" || $0 == "," || $0.isWhitespace }) else {
            return
        }

        if let link = NotifyDeviceLink(pastedText: text) {
            deviceIdField = link.deviceId
            tokenField = link.token
            return
        }

        // A URL with no token on it still names the device, and the gateway's
        // own /link response hands back exactly that shape. Take the half that
        // is there and leave the token field to say what is missing.
        if let deviceId = NotifyDeviceLink.deviceId(inPastedText: text) {
            deviceIdField = deviceId
        }
    }

    /// What the fields amount to, shown before anything is saved: a mistyped
    /// link and a working one look the same in a masked field, and a group link
    /// is as valid as an iPhone's but does something else.
    @ViewBuilder
    private var linkStatus: some View {
        if let pendingLink {
            if let reason = pendingLink.kind.liveActivityUnsupportedReason ?? pendingLink.kind.widgetUnsupportedReason {
                SettingsNote(reason, tone: .warning)
            }
            SettingsNote("Reads as \(pendingLink.deviceId) (\(pendingLink.kind.displayName)). Save it to store the pair.")
        } else if !deviceIdField.isEmpty || !tokenField.isEmpty {
            SettingsNote(incompleteEntryMessage, tone: .warning)
        } else if isLinked {
            if let reason = savedLiveActivityReason ?? savedWidgetReason {
                SettingsNote(reason, tone: .warning)
            }
            SettingsNote("Linked to \(linkedDeviceId) (\(linkedKind.displayName)).", tone: .good)
        } else {
            SettingsNote("Both values are in the Notify! app on your phone. You can paste its whole notification URL.")
        }
    }

    /// Says which half is missing or wrong, rather than that the pair is not
    /// valid. Two fields can only be incomplete in a small number of ways, and
    /// naming the one that applies is the difference between a hint and a
    /// verdict.
    private var incompleteEntryMessage: String {
        let deviceId = deviceIdField.trimmingCharacters(in: .whitespacesAndNewlines)

        if deviceId.isEmpty {
            return "Add the device ID as well."
        }
        if !NotifyDeviceLink.isValidDeviceId(deviceId) {
            return "That is not a Notify! device ID. An ID is 8 to 32 letters and digits, with no spaces."
        }
        return "Add the token as well. It sits beside the device ID in the Notify! app."
    }

    // MARK: - What gets published

    private var publishCard: some View {
        SettingsGroup {
            SettingsToggle(.phonePublish,
                           subtitle: isLinked
                               ? "Sends your quota percentages to Notify!, a third-party service that delivers them to your phone."
                               : "Link an iPhone first. It sends your quota percentages to Notify!, a third-party service.",
                           isOn: $settings.notifyEnabled)
            SettingsToggle(.phoneLiveActivity,
                           subtitle: savedLiveActivityReason
                               ?? "A tile on the Lock Screen. Open the Notify! app once on the phone first.",
                           isOn: $settings.notifyLiveActivityEnabled)
                .disabled(!linkSupportsLiveActivity)
            SettingsToggle(.phoneLockWidget,
                           subtitle: savedWidgetReason ?? "A gauge for one quota. iOS redraws it about every fifteen minutes.",
                           isOn: $settings.notifyWidgetEnabled)
                .disabled(!linkSupportsWidget)
            SettingsToggle(.phoneHomeWidget,
                           subtitle: savedScreenWidgetReason
                               ?? "The tile, always there. Turn it on in Notify! under Home Screen Widgets, then place it on the phone.",
                           isOn: $settings.notifyScreenWidgetEnabled)
                .disabled(!linkSupportsScreenWidget)
            // the Live Activity and the Home Screen widget share the tile; the gauge shows one quota
            SettingsChoice(.phoneTileOrder, subtitle: tileOrderExplanation, options: [.worstFirst, .fixed],
                           selection: $settings.notifyTileOrder) { $0 == .worstFirst ? "Lowest first" : "Fixed" }
            gauge
            VStack(alignment: .leading, spacing: 0) {
                SettingsRow(.phoneSendNow, subtitle: "Publishes the current numbers without waiting for the next refresh.") {
                    AyButton("Send now", height: 24, isBusy: isPublishing, busyTitle: "Sending") {
                        Task { await publishNow() }
                    }
                    .disabled(!settings.notifyEnabled || !linkSupportsAnySurface)
                }
                if let publishOutcome {
                    publishOutcome.note
                        .padding(.horizontal, AySize.rowPadding.width)
                        .padding(.bottom, AySize.rowPadding.height)
                }
            }
        }
        .disabled(!isLinked)
        .opacity(isLinked ? 1 : 0.6)
    }

    /// Which quota the Lock Screen widget shows. It stays on screen with the
    /// widget off, so a choice made earlier is never hidden.
    private var gauge: some View {
        SettingsRow(.phoneGauge, subtitle: isGaugeAutomatic
            ? "The Lock Screen widget shows the quota that needs attention most."
            : "The Lock Screen widget shows this one.") {
            HStack(spacing: 8) {
                SettingsPicker(label: "Gauge account", selection: gaugeAccount, options: [""] + gaugeProviders.map(\.id)) { id in
                    gaugeProviders.first { $0.id == id }.map { monitor.lineupName(of: $0) } ?? (id.isEmpty ? "Automatic" : id)
                }
                if !isGaugeAutomatic {
                    if gaugeQuotaOptions.isEmpty {
                        Text("No numbers yet").ayFont(12)
                    } else {
                        SettingsPicker(label: "Gauge quota", selection: $settings.notifyGaugeQuotaKey,
                                       options: gaugeQuotaOptions.map(\.quotaType.quotaKey)) { key in
                            gaugeQuotaOptions.first { $0.quotaType.quotaKey == key }.map { QuotaLabel($0).name } ?? "Automatic"
                        }
                    }
                }
            }
        }
        .disabled(!linkSupportsWidget || !settings.notifyWidgetEnabled)
        .opacity(settings.notifyWidgetEnabled ? 1 : 0.6)
    }

    private var gaugeAccount: Binding<String> {
        Binding(get: { settings.notifyGaugeProviderId }, set: { id in
            settings.notifyGaugeProviderId = id
            settings.notifyGaugeQuotaKey = ""
            if !id.isEmpty { selectFirstGaugeQuota() }
        })
    }

    // MARK: - Reading the state

    /// Whether both halves of a usable link are on file.
    private var isLinked: Bool {
        hasDeviceToken && !linkedDeviceId.isEmpty
    }

    /// The link the field currently spells out, or nil when it is empty or does
    /// not parse.
    private var pendingLink: NotifyDeviceLink? {
        NotifyDeviceLink(deviceId: deviceIdField, token: tokenField)
    }

    /// Which namespace the saved id belongs to, and so which surfaces the link
    /// can carry. Read from the id alone, which is the half of the link kept on
    /// hand here: the token stays in the Keychain, and it is the namespace that
    /// decides the surfaces anyway.
    ///
    /// With nothing saved the empty id lands on `.unrecognized`, which claims
    /// every surface. That is the right answer for this pane rather than a
    /// quirk to guard against: the publish card is already disabled wholesale
    /// on `isLinked`, and dimming its rows a second time would blame the user's
    /// phone for a link they have not pasted yet.
    private var linkedKind: NotifyDeviceKind {
        NotifyDeviceKind.kind(ofDeviceId: linkedDeviceId)
    }

    /// Whether the saved link can hold a tile.
    ///
    /// The surfaces are asked about separately even though the same three
    /// prefixes fail all of them today, because they fail for different reasons:
    /// the gateway refuses a Live Activity outright, while a widget is accepted
    /// and then drawn by nothing. Those are separate rules, and they could stop
    /// agreeing.
    private var linkSupportsLiveActivity: Bool {
        linkedKind.supportsLiveActivity
    }

    /// Whether a gauge written to the saved link would ever be drawn.
    private var linkSupportsWidget: Bool {
        linkedKind.supportsWidget
    }

    /// Whether a Home Screen tile written to the saved link would ever be drawn.
    /// The same answer as the Lock Screen widget today, asked separately because
    /// it is a separate route with its own rules.
    private var linkSupportsScreenWidget: Bool {
        linkedKind.supportsScreenWidget
    }

    /// Whether a publish has anywhere to land. It writes a tile, a gauge and a
    /// Home Screen tile and nothing else, so a link that can hold none of them
    /// leaves the button nothing to send.
    private var linkSupportsAnySurface: Bool {
        linkedKind.supportsAnySurface
    }

    /// The reason to show beside the Live Activity switch, and the one to show
    /// while the user is still typing, since for every kind that has a Live
    /// Activity problem that is the first thing they need to know.
    private var savedLiveActivityReason: String? {
        isLinked ? linkedKind.liveActivityUnsupportedReason : nil
    }

    /// Only a group has one of these. Every real device can keep a widget.
    private var savedWidgetReason: String? {
        isLinked ? linkedKind.widgetUnsupportedReason : nil
    }

    /// The same, for the Home Screen widget, which a group cannot keep either.
    private var savedScreenWidgetReason: String? {
        isLinked ? linkedKind.screenWidgetUnsupportedReason : nil
    }

    private var gaugeProviders: [Account] {
        monitor.lineup
    }

    /// What the chosen arrangement means for the person reading the Lock
    /// Screen, in one sentence. The tile's colour and bar follow the lowest
    /// quota either way, so the difference is only about where the windows sit.
    private var tileOrderExplanation: String {
        switch settings.notifyTileOrder {
        case .worstFirst:
            return "The lowest quota comes first, and the row moves as the numbers move."
        case .fixed:
            return "Each provider's windows sit together and stay where they are. The lowest quota still colours the tile."
        }
    }

    private var isGaugeAutomatic: Bool {
        settings.notifyGaugeProviderId.isEmpty
    }

    private var selectedGaugeProvider: Account? {
        gaugeProviders.first { $0.id == settings.notifyGaugeProviderId }
    }

    private var gaugeQuotaOptions: [UsageQuota] {
        selectedGaugeProvider?.snapshot?.quotas ?? []
    }

    // MARK: - Actions

    private func refreshLinkState() {
        linkedDeviceId = settings.notify.notifyDeviceId()
        hasDeviceToken = settings.notify.hasNotifyDeviceToken()
        tokenIsInKeychain = settings.notify.notifyDeviceTokenIsSecure()
    }

    private func saveLink() {
        guard let link = pendingLink else { return }

        // The repository decides whether the previous device's handles survive
        // this, because it is the only part of that rule that can be tested: a
        // link naming the same phone keeps them, a different phone does not.
        settings.notify.saveNotifyDeviceLink(link)

        refreshLinkState()

        // Saving a secret can fail, and it fails silently: the credential store
        // has no way to report a refusal, and the Keychain does refuse an
        // ad-hoc signed build. Pressing Save and watching nothing at all happen
        // is the worst version of that, so the pane asks whether the token is
        // actually on file before it congratulates anyone.
        guard hasDeviceToken else {
            verifyOutcome = NotifyActionOutcome(
                message: "Could not store the token on this Mac. Check Console for a Keychain error from ay-bar, and try again.",
                isFailure: true
            )
            return
        }

        deviceIdField = ""
        tokenField = ""
        verifyOutcome = nil
        publishOutcome = nil

        // Never the id and never the token. The gateway answers a wrong token
        // and an unknown device with the same 403, so naming either would tell
        // a log reader nothing they could act on.
        AppLog.credentials.info("Saved a Notify! device link")

        // Credentials live outside observable state, so the publish driver has
        // no way to notice this on its own.
        NotificationCenter.default.post(name: .notifySettingsChanged, object: nil)
    }

    private func removeLink() {
        settings.notify.setNotifyDeviceId("")
        settings.notify.deleteNotifyDeviceToken()

        // The handles name a tile and two widgets belonging to credentials that
        // are now gone. Keeping them would risk writing to a stranger's surface
        // if the gateway ever reuses an id, so a later link starts by creating
        // its own.
        settings.notify.setNotifyActivityId(nil)
        settings.notify.setNotifyWidgetId(nil)
        settings.notify.setNotifyScreenWidgetId(nil)

        deviceIdField = ""
        tokenField = ""
        verifyOutcome = nil
        publishOutcome = nil
        refreshLinkState()

        AppLog.credentials.info("Removed the Notify! device link")
    }

    private func verifyDevice() async {
        isVerifying = true
        verifyOutcome = nil
        defer { isVerifying = false }

        guard let link = settings.notify.notifyDeviceLink() else {
            verifyOutcome = NotifyActionOutcome(message: "Save a device link first.", isFailure: true)
            return
        }

        do {
            let info = try await NotifyGatewayClient().deviceInfo(link: link)
            verifyOutcome = NotifyActionOutcome(message: info.displayDescription, isFailure: false)
        } catch {
            verifyOutcome = NotifyActionOutcome(message: error.localizedDescription, isFailure: true)
        }
    }

    /// Publishes the current reading on the spot.
    ///
    /// The pane deliberately owns none of this. The driver holds the stored tile
    /// and widget handles, the single in-flight publish, and the recovery paths
    /// for a dismissed tile and a refused handle. A second copy here would race
    /// the first over the same two handles.
    private func publishNow() async {
        isPublishing = true
        publishOutcome = nil
        defer { isPublishing = false }

        if let failure = await driver.publishNow() {
            publishOutcome = NotifyActionOutcome(message: failure, isFailure: true)
        } else {
            publishOutcome = NotifyActionOutcome(
                message: "Sent. It can take a moment to appear, and iOS redraws a widget on its own schedule.",
                isFailure: false
            )
        }
    }

    /// Points the gauge at the newly chosen provider's first window, so picking
    /// a provider is one click rather than two. An empty quota key would fall
    /// back to automatic and quietly ignore the provider just chosen.
    private func selectFirstGaugeQuota() {
        guard let first = gaugeQuotaOptions.first else { return }
        settings.notifyGaugeQuotaKey = first.quotaType.quotaKey
    }
}

/// The outcome of one button press, shown until the next one. Its tone is
/// carried apart from the text: the gateway writes that text, and a word read
/// out of it would eventually paint a failure as a success.
private struct NotifyActionOutcome {
    let message: String
    let isFailure: Bool

    @MainActor var note: some View { SettingsNote(message, tone: isFailure ? .error : .good) }
}
