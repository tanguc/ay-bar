import AppKit
import SwiftUI
import Domain
import Providers

/// Adds an account in place: a name if the person wants one, then one of the
/// ways the provider's definition has. The account is kept once ay-bar knows
/// whose it is; a first refresh then says whether its numbers can be read.
struct NewAccountCard: View {
    let provider: Provider
    let close: () -> Void

    private enum Step {
        case filling
        case signingIn(Task<Void, Never>)
        case checking(Account)
        case unreadable(Account, String)
    }

    @Environment(\.appTheme) private var theme
    @State private var step: Step = .filling
    @State private var way: AddAccountWay?
    @State private var name = ""
    @State private var entered: [String: String] = [:]
    @State private var problem: String?

    private var text: AccountsCardText { AccountsCardText(provider: provider) }
    private var chosenWay: AddAccountWay? { way ?? text.ways.first?.way }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New \(provider.name) account")
                .ayFont(13, .semibold)
                .foregroundStyle(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ayCard(radius: AySize.settingsCardRadius, border: theme.accentPrimary)
        .onDisappear { if case .signingIn(let task) = step { task.cancel() } }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .filling:
            VStack(alignment: .leading, spacing: 5) {
                SettingsFieldLabel(text: "Name")
                SettingsTextField(placeholder: "Optional, its email otherwise", text: $name, label: "Name of the new account")
                    .onSubmit(start)
            }
            if text.ways.count > 1 {
                SettingsPills(options: text.ways.map(\.label), label: { $0 },
                              isSelected: { label in text.ways.first { $0.label == label }?.way == chosenWay },
                              choose: { label in way = text.ways.first { $0.label == label }?.way })
            }
            if chosenWay == .form {
                ForEach(text.fields) { setting in
                    SettingField(setting: setting, value: Binding(
                        get: { setting.value(from: entered[setting.id]) },
                        set: { entered[setting.id] = $0 }
                    ))
                }
            }
            if let problem { SettingsNote(problem, tone: .error) }
            HStack(spacing: 8) {
                SettingsNote(hint)
                Spacer(minLength: 0)
                cancelButton(close)
                AyButton(actionTitle, kind: .main, height: 24, action: start)
            }

        case .signingIn(let task):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Finish signing in in your browser.").ayFont(12).foregroundStyle(theme.textPrimary)
            }
            HStack(spacing: 8) {
                SettingsNote("ay-bar made a new folder for this login. Your usual \(provider.name) login isn't touched.")
                Spacer(minLength: 0)
                cancelButton { task.cancel(); step = .filling }
            }

        case .checking(let account):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Added \(AppSettings.shared.label(of: account, in: provider)). Reading its usage.")
                    .ayFont(12)
                    .foregroundStyle(theme.textPrimary)
            }

        case .unreadable(let account, let reason):
            SettingsNote("Its usage can't be read: \(reason)", tone: .error)
            HStack(spacing: 8) {
                AyButton("Remove it", kind: .destructive, height: 24) {
                    provider.accounts.remove(account)
                    step = .filling
                }
                Spacer(minLength: 0)
                // only a login ay-bar knows the owner of may stay unread
                if account.madeBy != .form { AyButton("Keep it", height: 24, action: close) }
                AyButton("Try again", kind: .main, height: 24) { check(account) }
            }
        }
    }

    private func cancelButton(_ action: @escaping () -> Void) -> some View {
        AyButton("Cancel", kind: .plain, height: 24, action: action).keyboardShortcut(.cancelAction)
    }

    private var hint: String {
        switch chosenWay {
        case .signIn: "Opens your browser to sign in"
        case .folder: "Uses a login that is already on this Mac"
        case .form: "Keys are saved in your Keychain"
        case nil: ""
        }
    }

    private var actionTitle: String {
        switch chosenWay {
        case .folder: "Choose folder"
        case .form: "Add"
        case .signIn, nil: "Sign in"
        }
    }

    private func start() {
        problem = nil
        switch chosenWay {
        case .signIn: signIn()
        case .folder: chooseFolder()
        case .form: add { try provider.accounts.add(filling: entered) }
        case nil: break
        }
    }

    private func signIn() {
        step = .signingIn(Task { @MainActor in
            do {
                let account = try await provider.accounts.signIn()
                added(account)
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                problem = error.localizedDescription
                step = .filling
            }
        })
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = "Add account"
        panel.message = "Choose the folder this \(provider.name) login lives in."
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            add { try provider.accounts.add(signedInAt: url) }
        }
    }

    private func add(_ make: () throws -> Account) {
        do {
            added(try make())
        } catch {
            problem = error.localizedDescription
        }
    }

    private func added(_ account: Account) {
        let typed = name.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty, typed != account.accountEmail { provider.accounts.rename(account, to: typed) }
        check(account)
    }

    private func check(_ account: Account) {
        step = .checking(account)
        Task { @MainActor in
            do {
                try await provider.refresh(account)
                close()
            } catch {
                step = .unreadable(account, error.localizedDescription)
            }
        }
    }
}
