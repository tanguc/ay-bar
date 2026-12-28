import AppKit
import SwiftUI
import Domain
import Providers

/// Every account of a provider, a card each, and the card that adds one in
/// place. *Edit* opens a card for its name, its pause, its menu bar pin, its
/// place and its removal. The words are the definition's (`AccountsCardText`).
struct AccountCards: View {
    let provider: Provider
    let monitor: QuotaMonitor
    @Binding var adding: Bool

    @State private var editing: String?

    private var text: AccountsCardText { AccountsCardText(provider: provider) }
    /// Without an `accounts` part in its definition a provider has the one login
    private var canEdit: Bool { provider.definition.accounts != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(provider.accounts.enumerated()), id: \.element.id) { index, account in
                AccountSettingsCard(provider: provider, account: account, index: index, text: text, monitor: monitor,
                            isEditing: editing == account.id,
                            edit: canEdit ? { editing = editing == account.id ? nil : account.id } : nil)
                    .draggable(account.id)
                    .dropDestination(for: String.self) { ids, _ in
                        guard let moved = provider.accounts.first(where: { $0.id == ids.first }) else { return false }
                        provider.accounts.move(moved, to: index)
                        return true
                    }
            }
        }
        .settingsItem(.accounts)

        if adding {
            NewAccountCard(provider: provider) { adding = false }
                .settingsItem(.addAccount)
        }

        if let inUse = provider.inUse, inUse.offersChoice {
            SettingsGroup(SettingsItem.newSessions.title) {
                InUseSettingsSection(inUse: inUse).settingsRowPadding()
            }
            .settingsItem(.newSessions)
        }
    }
}

/// One account: its name and plan, its address, and what it needs.
private struct AccountSettingsCard: View {
    let provider: Provider
    let account: Account
    let index: Int
    let text: AccountsCardText
    let monitor: QuotaMonitor
    let isEditing: Bool
    let edit: (() -> Void)?

    @Environment(\.appTheme) private var theme
    @Environment(NewSessions.self) private var newSessions
    @State private var settings = AppSettings.shared
    @State private var name = ""
    @State private var otherGateways: [OtherGateway] = []
    @State private var isRemoving = false
    @State private var isSigningIn = false
    @State private var help: String?

    private var isPinned: Bool { settings.menuBarProviderIds.contains(account.id) }
    private var shownName: String { settings.label(of: account, in: provider) }
    private var turnOn: AccountTurnOn? { .of(account, in: provider) }

    private var detail: String {
        if let email = account.accountEmail, email != shownName { return settings.shownEmail(email) }
        return account.isDefault ? text.defaultLoginDescription : ""
    }

    private var state: (text: String, isProblem: Bool)? {
        if account.isPaused { return ("Paused", false) }
        if account.isTurnedOff { return (GatewayAddAccountWords.turnedOff, false) }
        if let words = text.neverSignedIn(account) { return (words, false) }
        if text.needsReauth(account) { return ("Login broken", true) }
        if case .planEnded = AccountState.of(account) { return (AccountState.planEnded(nextTry: nil).words ?? "", true) }
        if provider.inUse?.isInUse(account) == true { return ("In use", false) }
        return account.percentLeft.map { ("\(Int($0))% left", false) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(shownName)
                            .ayFont(13, .semibold)
                            .foregroundStyle(account.isCounted ? theme.textPrimary : theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let plan = account.snapshot?.accountTier?.badgeText {
                            Text(plan).ayFont(11).foregroundStyle(theme.textTertiary).lineLimit(1).fixedSize()
                        }
                    }
                    if !detail.isEmpty {
                        Text(detail)
                            .ayNumber(11.5)
                            .foregroundStyle(theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .help(shownName)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if let state {
                    Text(state.text).ayFont(12).foregroundStyle(state.isProblem ? theme.errorColor : theme.textSecondary).fixedSize()
                }
                if let turnOn {
                    AyButton("Turn on", height: 24, isBusy: turnOn.isBusy, busyTitle: "Turning on", action: turnOn.run)
                        .help(GatewayAddAccountWords.turnOnHelp)
                        .accessibilityLabel("Turn on \(shownName)")
                } else if text.needsReauth(account) {
                    AyButton("Sign in again", height: 24, isBusy: isSigningIn, action: signInAgain)
                        .accessibilityLabel("Sign in to \(shownName) again")
                } else if AccountState.of(account) == .notSignedIn {
                    AyButton("Sign in", height: 24, isBusy: isSigningIn, action: signInAgain)
                        .accessibilityLabel("Sign in to \(shownName)")
                }
                if let edit {
                    AyButton(isEditing ? "Done" : "Edit", height: 24) {
                        if isEditing {
                            rename()
                            saveGateways()
                        }
                        edit()
                    }
                    .accessibilityLabel(isEditing ? "Done editing \(shownName)" : "Edit \(shownName)")
                }
            }
            if let error = turnOn?.error { SettingsNote(error, tone: .error) }
            if let help { SettingsNote(help) }
            if isEditing { editor }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ayCard(radius: AySize.settingsCardRadius)
        .confirmationDialog("Remove \(shownName)?", isPresented: $isRemoving) {
            Button("Remove", role: .destructive, action: remove)
        } message: {
            Text(text.removeMessage(for: account))
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            AyDivider()
            VStack(alignment: .leading, spacing: 5) {
                SettingsFieldLabel(text: "Name")
                SettingsTextField(placeholder: account.accountEmail.map(settings.shown) ?? "Name", text: $name, label: "Account name")
                    .onSubmit(rename)
            }
            .onAppear { name = account.label }
            option("Show in the menu bar", isOn: Binding(get: { isPinned }, set: { pin($0) }))
                .disabled(isPinned ? settings.menuBarProviderIds.count == 1 : settings.menuBarProviderIds.count >= 3)
            // the same door the popover's account menu comes through
            option("Pause updates", isOn: Binding(get: { account.isPaused },
                                          set: { $0 ? monitor.pause(account) : monitor.resume(account) }))
            if let inUse = provider.inUse, inUse.canBeInUse(account) {
                option("Use for new terminal sessions", isOn: Binding(get: { inUse.isInUse(account) },
                                                                      set: { if $0 { newSessions.use(account) } }))
            }
            if account.usageHistory?.gateway != nil {
                OtherGatewaysEditor(gateways: $otherGateways, save: saveGateways)
                    .onAppear { otherGateways = provider.accounts.otherGateways(of: account) }
            }
            HStack(spacing: 6) {
                if provider.accounts.count > 1 {
                    AyIconButton(icon: "chevron.up", label: "Move \(shownName) up") { provider.accounts.move(account, to: index - 1) }
                        .disabled(index == 0)
                    AyIconButton(icon: "chevron.down", label: "Move \(shownName) down") { provider.accounts.move(account, to: index + 1) }
                        .disabled(index == provider.accounts.count - 1)
                }
                Spacer(minLength: 0)
                if !account.isDefault {
                    AyButton("Remove account", kind: .destructive, height: 24) { isRemoving = true }
                }
            }
        }
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).ayFont(12.5).foregroundStyle(theme.textPrimary)
            Spacer(minLength: 0)
            AySwitch("\(title), \(shownName)", isOn: isOn)
        }
    }

    private func rename() {
        guard name != account.label else { return }
        provider.accounts.rename(account, to: name)
    }

    private func saveGateways() { provider.accounts.setOtherGateways(otherGateways, of: account) }

    private func pin(_ wanted: Bool) {
        let others = settings.menuBarProviderIds.filter { $0 != account.id }
        if wanted {
            // a pin is a choice of one's own, so the item stops following the tightest quota
            settings.menuBarShows = .chosen
            settings.setMenuBarProviderIds(others + [account.id])
        } else if !others.isEmpty {
            settings.setMenuBarProviderIds(others)
        }
    }

    private func signInAgain() {
        if let signIn = GatewaySignIn.of(account, in: provider, name: shownName) {
            GatewayAccountsModel.shared.begin(signIn)
            SettingsRoute.shared.open(.gateway, item: .gatewayAccounts)
            return
        }
        if let words = text.reauthHelp(for: account) {
            help = words
            return
        }
        isSigningIn = true
        help = "Finish signing in in your browser."
        Task {
            defer { isSigningIn = false }
            do {
                try await provider.accounts.signInAgain(account)
                try await provider.refresh(account)
                help = nil
            } catch {
                help = error.localizedDescription
            }
        }
    }

    private func remove() {
        provider.accounts.remove(account)
        let remaining = settings.menuBarProviderIds.filter { $0 != account.id }
        settings.setMenuBarProviderIds(remaining.isEmpty ? [provider.id] : remaining)
        if monitor.selectedProviderId == account.id { monitor.selectedProviderId = provider.id }
    }
}
