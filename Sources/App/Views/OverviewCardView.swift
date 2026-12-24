import SwiftUI
import Domain

/// The *All* page: a two-column grid of cards, one per provider, with the
/// counts above it (docs/features/monitoring/all-providers/design.md).
struct OverviewPageView: View {
    let overview: Overview
    /// What the account's own page says about it
    let state: (OverviewCard.Login) -> AccountState
    let open: (OverviewCard) -> Void

    var body: some View {
        VStack(spacing: 10) {
            OverviewCounts(overview: overview)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(overview.cards) { card in
                    OverviewCardView(card: card, state: state) { open(card) }
                }
            }
        }
    }
}

/// The *All* page in **Bars**: a row per provider, a line per quota the
/// person watches, every bar drawn from the same place so two providers can be
/// read against each other down the column (docs/features/monitoring/all-providers/design.md).
struct OverviewBarsPageView: View {
    let overview: Overview
    /// What the account's own page says about it
    let state: (OverviewCard.Login) -> AccountState
    let open: (OverviewCard) -> Void

    var body: some View {
        VStack(spacing: 10) {
            OverviewCounts(overview: overview)
            VStack(spacing: 8) {
                ForEach(overview.cards) { card in
                    OverviewBarRowView(card: card, state: state) { open(card) }
                }
            }
        }
    }
}

/// How many accounts are at each level: capsules both styles show above the page.
private struct OverviewCounts: View {
    let overview: Overview

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            ForEach([QuotaStatus.depleted, .critical, .warning, .healthy], id: \.self) { status in
                let accounts = overview.count(at: status)
                if accounts > 0 { count("\(accounts) \(status.spoken)", theme.statusColor(for: status)) }
            }
            Spacer(minLength: 0)
        }
    }

    private func count(_ text: String, _ color: Color) -> some View {
        Text(text)
            .popoverFont(10, weight: .semibold)
            .foregroundStyle(theme.textPrimary)
            // all four fit the row only when a little smaller
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(color.opacity(0.18))
                    .overlay(Capsule().stroke(color.opacity(0.5), lineWidth: 1))
            )
    }
}

/// One provider in **Bars**: its word, then one line per quota it watches.
/// A tap opens the provider's page, as a card does.
struct OverviewBarRowView: View {
    let card: OverviewCard
    let state: (OverviewCard.Login) -> AccountState
    let open: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared
    @State private var isHovering = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    ProviderIconView(providerId: card.id, size: 16, showGlow: false)
                    Text(settings.shown(card.name))
                        .popoverFont(11, weight: .semibold)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if !card.namesLogins, card.status != nil {
                        Text(card.badge.badgeText)
                            .popoverFont(9, weight: .semibold)
                            .foregroundStyle(card.badge.badgeColor(theme))
                    }
                }
                ForEach(card.logins, id: \.id) { account($0) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius)
                        .fill(theme.cardGradient)
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius)
                        .stroke(theme.glassBorder, lineWidth: 1)
                }
            )
            .contentShape(.rect)
            .scaleEffect(isHovering ? 1.01 : 1.0)
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Open \(settings.shown(card.name))")
    }
}

extension OverviewBarRowView {
    /// One account's lines, under its name when that says more than the provider's
    private func account(_ login: OverviewCard.Login) -> some View {
        let badge = ProviderBadgeState(of: [login.state], quotaStatus: login.status)
        let lines = card.lines(of: login)
        return VStack(alignment: .leading, spacing: 5) {
            if card.namesLogins {
                HStack(spacing: 6) {
                    Text(login.name)
                        .popoverFont(10, weight: .semibold)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if login.status != nil {
                        Text(badge.badgeText)
                            .popoverFont(9, weight: .semibold)
                            .foregroundStyle(badge.badgeColor(theme))
                    }
                }
                .padding(.top, 3)
            }
            if lines.isEmpty {
                MissingNumbers(state: state(login), badge: badge)
            } else {
                // Keyed by the quota, not the row's offset: a refresh can
                // reorder lines, and identity by position would hand one
                // line's view to another quota's content.
                ForEach(Array(lines.enumerated()), id: \.element.quotaType) { index, quota in
                    OverviewQuotaLineView(quota: quota, delay: Double(index) * 0.05)
                }
            }
        }
    }
}

/// One quota in a **Bars** row: its label and reset on the left, its bar in
/// the fixed middle, its percentage on the right. The label and the number
/// are held at a fixed width so every bar on the page starts and ends in the
/// same place — that is what makes two providers comparable.
private struct OverviewQuotaLineView: View {
    let quota: UsageQuota
    let delay: Double

    @Environment(\.appTheme) private var theme
    @Environment(\.popoverTextSize) private var popoverTextSize
    @State private var settings = AppSettings.shared

    /// Held columns so every bar on the page starts and ends in the same
    /// place. They scale with the popover's text size, which widens the
    /// popover by the same factor — the bar keeps its share of the row.
    private var labelWidth: CGFloat { popoverTextSize.scaled(82) }
    private var valueWidth: CGFloat { popoverTextSize.scaled(46) }

    var body: some View {
        HStack(spacing: 8) {
            label
                .frame(width: labelWidth, alignment: .leading)
            bar
                .frame(maxWidth: .infinity)
            value
                .frame(width: valueWidth, alignment: .trailing)
        }
        // A minimum, not a height: the label is two lines when a quota has a
        // reset, and at a larger text size a fixed height would compress them.
        .frame(minHeight: 20)
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .popoverFont(10, weight: .semibold)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            // "2d 1h" fits the held column; the full sentence is in the help
            if let reset = QuotaLineText.shortReset(quota) {
                Text(reset)
                    .popoverFont(9, weight: .medium)
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(fullReset ?? reset)
            }
        }
        // The name is what tells two quotas apart, so it stays readable when
        // the column has to cut it.
        .help([title, fullReset].compactMap(\.self).joined(separator: "\n"))
    }

    /// The page's own bar, on the mode the person chose. A balance with no
    /// ceiling has no percentage, so it gets no bar rather than a false one.
    @ViewBuilder
    private var bar: some View {
        if !quota.isBalance {
            QuotaCardBar(quota: quota, delay: delay)
        }
    }

    /// A percentage in the person's display mode; a balance as its amount.
    private var value: some View {
        Text(text)
            .popoverDisplayFont(11)
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var fullReset: String? { QuotaLineText.fullReset(quota) }

    private var text: String { QuotaLineText.value(quota, mode: settings.usageDisplayMode) }

    private var title: String { QuotaLineText.title(quota) }
}

/// Why there is nothing to draw, in the words of the account's own page
private struct MissingNumbers: View {
    let state: AccountState
    /// For numbers with no limit in them
    let badge: ProviderBadgeState

    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(state.words ?? badge.badgeText)
            .popoverFont(10, weight: .semibold)
            .foregroundStyle(theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One provider on *All*: its badge, its tightest quota as a ring, the next
/// quota under it. A tap opens the provider's page.
struct OverviewCardView: View {
    let card: OverviewCard
    let state: (OverviewCard.Login) -> AccountState
    let open: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var settings = AppSettings.shared
    @State private var isHovering = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ProviderIconView(providerId: card.id, size: 18, showGlow: false)
                    Text(settings.shown(card.name))
                        .popoverFont(12, weight: .semibold)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    ring
                    VStack(alignment: .leading, spacing: 4) {
                        if let tightest = card.tightest {
                            row(tightest, login: card.tightestLogin)
                            if let next = card.next { row(next, login: nil) }
                        } else {
                            MissingNumbers(state: card.missing(state), badge: card.badge)
                        }
                    }
                    Spacer(minLength: 0)
                }
                HStack {
                    Text(card.loginCount > 1 ? "\(card.loginCount) accounts" : card.namesLogins ? card.logins[0].name : " ")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if card.status != nil {
                        Text(card.badge.badgeText)
                            .foregroundStyle(card.badge.badgeColor(theme))
                    }
                }
                .popoverFont(9, weight: .semibold)
                .foregroundStyle(theme.textTertiary)
            }
            .padding(10)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius)
                        .fill(theme.cardGradient)
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius)
                        .stroke(theme.glassBorder, lineWidth: 1)
                }
            )
            .contentShape(.rect)
            .scaleEffect(isHovering ? 1.015 : 1.0)
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Open \(settings.shown(card.name))")
    }

    /// The tightest quota as a ring; `--` with no numbers.
    private var ring: some View {
        let quota = card.tightest
        let color = quota.map { theme.statusColor(for: $0.status(under: settings.statusPolicy)) } ?? theme.textTertiary
        let progress = quota.map { $0.displayProgressPercent(mode: settings.usageDisplayMode) / 100 } ?? 0
        return ZStack {
            Circle()
                .stroke(theme.textTertiary.opacity(0.3), lineWidth: 5)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(quota.map(value) ?? "--")
                .popoverDisplayFont(12)
                .foregroundStyle(theme.textPrimary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(6)
        }
        .frame(width: 48, height: 48)
    }

    private func row(_ quota: UsageQuota, login: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(title(quota, login: login))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(value(quota))
            }
            .popoverFont(10, weight: .semibold)
            .foregroundStyle(theme.textPrimary)
            if let reset = QuotaLineText.shortReset(quota) {
                Text(reset)
                    .popoverFont(9, weight: .medium)
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(QuotaLineText.fullReset(quota) ?? reset)
            }
        }
        .help([title(quota, login: login), QuotaLineText.fullReset(quota)].compactMap(\.self).joined(separator: "\n"))
    }

    private func title(_ quota: UsageQuota, login: String?) -> String {
        QuotaLineText.title(quota, login: login, shown: { $0 })
    }

    /// A percentage in the person's display mode; a balance as its amount.
    private func value(_ quota: UsageQuota) -> String {
        QuotaLineText.value(quota, mode: settings.usageDisplayMode)
    }
}
