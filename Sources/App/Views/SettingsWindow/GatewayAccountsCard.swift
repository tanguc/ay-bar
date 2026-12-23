import AppKit
import SwiftUI
import Domain

/// The gateway's accounts, and "Add account": the gateway runs the OAuth
/// login and keeps the credential; ay-bar opens the page and waits for it.
/// Everything changes in place, with no transition.
struct GatewayAccountsCard: View {
    @Environment(\.appTheme) private var theme

    private let model = GatewayAccountsModel.shared

    var body: some View {
        SettingsCard {
            SettingsRow(title: "Accounts", subtitle: "The logins the gateway holds. Adding one runs the gateway's own sign-in, no terminal needed.") {
                HStack(spacing: 8) {
                    SettingsActionButton(
                        title: model.listPhase == .loading ? "Loading..." : "Refresh",
                        iconName: "arrow.clockwise",
                        style: .secondary,
                        isBusy: model.listPhase == .loading
                    ) {
                        Task { await model.refreshAccounts() }
                    }
                    .disabled(model.listPhase == .loading)
                    .accessibilityLabel("Refresh gateway accounts")

                    SettingsActionButton(title: "Add Account", iconName: "person.badge.plus", isBusy: model.login == .loadingProviders) {
                        Task { await model.showProviders() }
                    }
                    .disabled(model.login.isRunning)
                }
            }

            loginSection

            if case let .failed(error) = model.listPhase, error != .noKey {
                SettingsRowDivider()
                message(GatewayAddAccountWords.error(error), tone: theme.statusCritical)
            }

            if let accounts = model.accounts {
                if accounts.isEmpty {
                    SettingsRowDivider()
                    message("The gateway holds no account yet.", tone: theme.textSecondary)
                }
                ForEach(accounts) { account in
                    SettingsRowDivider()
                    SettingsRow(title: AppSettings.shared.shown(account.identity ?? account.id),
                                subtitle: GatewayAddAccountWords.accountLine(account)) {
                        EmptyView()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - Login

    @ViewBuilder
    private var loginSection: some View {
        switch model.login {
        case .idle, .loadingProviders:
            EmptyView()
        case let .choosing(providers):
            SettingsRowDivider()
            providerChoice(providers)
        case let .starting(provider):
            SettingsRowDivider()
            progress("Asking the gateway for the \(provider.name) sign-in page...")
        case let .waiting(provider, start):
            SettingsRowDivider()
            waiting(provider, start)
        case let .signedIn(provider, identity, warning):
            SettingsRowDivider()
            VStack(alignment: .leading, spacing: 6) {
                message(GatewayAddAccountWords.signedIn(provider, identity: identity.map(AppSettings.shared.shown)), tone: theme.statusHealthy)
                if let warning {
                    message("The gateway noted: \(warning)", tone: theme.statusWarning)
                }
                note(GatewayAddAccountWords.afterSignIn(provider))
                closeButton
            }
        case let .failed(_, text):
            SettingsRowDivider()
            VStack(alignment: .leading, spacing: 6) {
                message(text, tone: theme.statusCritical)
                closeButton
            }
        case let .timedOut(provider, minutes):
            SettingsRowDivider()
            VStack(alignment: .leading, spacing: 6) {
                message(GatewayAddAccountWords.timedOut(provider, minutes: minutes), tone: theme.statusWarning)
                closeButton
            }
        case let .cancelled(provider):
            SettingsRowDivider()
            VStack(alignment: .leading, spacing: 6) {
                message(GatewayAddAccountWords.cancelled(provider), tone: theme.textSecondary)
                closeButton
            }
        }
    }

    private func providerChoice(_ providers: [GatewayLoginProvider]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsFieldLabel(text: "SIGN IN TO")
            ForEach(providers) { provider in
                SettingsRow(title: provider.name, subtitle: GatewayAddAccountWords.providerNote(provider, remoteHost: model.remoteHost)) {
                    SettingsActionButton(title: "Sign In", iconName: "arrow.up.forward.app", style: .secondary) {
                        model.begin(provider)
                    }
                    .accessibilityLabel("Sign in to \(provider.name)")
                }
            }
            SettingsActionButton(title: "Cancel", iconName: "xmark", style: .secondary) { model.dismiss() }
        }
    }

    private func waiting(_ provider: GatewayLoginProvider, _ start: GatewayLoginStart) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            progress("Waiting for the \(provider.name) sign-in")
            if let host = model.remoteHost, model.needsBrowserOnGateway(start.flow) {
                message(GatewayAddAccountWords.browserOnGateway(host: host), tone: theme.statusWarning)
            } else {
                note(GatewayAddAccountWords.waiting(start))
            }
            if let code = start.userCode {
                HStack(spacing: 8) {
                    Text(code)
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.textPrimary)
                        .textSelection(.enabled)
                    SettingsActionButton(title: "Copy Code", iconName: "doc.on.doc", style: .secondary) { copy(code) }
                }
            }
            Text(start.url.absoluteString)
                .font(theme.font(size: 10, weight: .medium))
                .foregroundStyle(theme.textTertiary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            HStack(spacing: 8) {
                if !model.needsBrowserOnGateway(start.flow) {
                    SettingsActionButton(title: "Open Again", iconName: "safari", style: .secondary) { model.reopen() }
                }
                SettingsActionButton(title: "Copy Link", iconName: "link", style: .secondary) { copy(start.url.absoluteString) }
                SettingsActionButton(title: "Cancel", iconName: "xmark", style: .destructive) { model.cancel() }
                Spacer()
            }
        }
    }

    private var closeButton: some View {
        SettingsActionButton(title: "Close", iconName: "xmark", style: .secondary) { model.dismiss() }
    }

    // MARK: - Pieces

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 8) {
            // a still icon: no spinner, the owner wants nothing moving
            Image(systemName: "hourglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.textSecondary)
            Text(text)
                .font(theme.font(size: 11, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
        }
    }

    private func message(_ text: String, tone: Color) -> some View {
        Text(text)
            .font(theme.font(size: 11, weight: .medium))
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(theme.font(size: 10, weight: .medium))
            .foregroundStyle(theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
