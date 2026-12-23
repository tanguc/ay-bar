import Domain
import SwiftUI

/// The *All* page: a card per provider with a row per account, each row the
/// limit that runs out first.
struct AllAccountsPage: View {
    let overview: Overview
    let open: (OverviewCard) -> Void
    @Environment(\.popoverTextSize) private var textSize
    private var settings: AppSettings { .shared }

    var body: some View {
        let names = overview.cards.map { settings.shortNames($0.logins.map(\.name)) }
        let columns = RowColumns(names: Array(names.joined()), font: textSize.scaled(11.5), room: textSize.scaled(64), values: overview.cards.flatMap(\.logins).map {
            AccountRow.reading($0, mode: settings.usageDisplayMode)?.value ?? ""
        })
        AySection(title: "Every account", note: "Limit that runs out first") {
            VStack(spacing: AySize.cardSpacing) {
                ForEach(Array(zip(overview.cards, names)), id: \.0.id) { card, names in
                    ProviderCard(card: card, names: names, columns: columns, settings: settings) { open(card) }
                }
            }
        }
    }
}

/// The widths every row of the page shares, so its blocks line up
private struct RowColumns {
    let name: CGFloat
    let value: CGFloat

    /// - Parameter room: what the narrow column holds at the person's text size
    init(names: [String], font: CGFloat, room: CGFloat, values: [String]) {
        let face = NSFont.systemFont(ofSize: font)
        name = names.contains { ($0 as NSString).size(withAttributes: [.font: face]).width > room } ? 104 : 64
        value = values.contains { $0.count > 4 } ? 52 : 36
    }
}

private struct ProviderCard: View {
    let card: OverviewCard
    let names: [String]
    let columns: RowColumns
    let settings: AppSettings
    let open: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var isHovering = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(settings.shown(card.name)).ayFont(12.5, .semibold).foregroundStyle(theme.textPrimary).lineLimit(1)
                    Text(card.logins.count == 1 ? "1 account" : "\(card.logins.count) accounts")
                        .ayFont(10.5).foregroundStyle(theme.textTertiary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").ayFont(9, .bold).foregroundStyle(theme.textTertiary)
                        .accessibilityHidden(true)
                }
                ForEach(Array(zip(card.logins, names)), id: \.0.id) { login, name in
                    AccountRow(name: name, fullName: settings.shown(login.name), columns: columns, login: login, mode: settings.usageDisplayMode)
                }
            }
            .padding(.horizontal, AySize.cardPadding.width)
            .padding(.vertical, AySize.cardPadding.height)
            .ayCard(border: isCritical ? theme.statusColor(for: .critical).opacity(0.7) : nil, isRaised: isHovering)
            .contentShape(.rect)
        }
        .ayButtonStyle(radius: AySize.cardRadius)
        .onHover { isHovering = $0 }
        .accessibilityHint("Opens \(card.name)")
    }

    private var isCritical: Bool { card.logins.contains { !$0.state.failed && ($0.status ?? .healthy) >= .critical } }
}

private struct AccountRow: View {
    let name: String
    let fullName: String
    let columns: RowColumns
    let login: OverviewCard.Login
    let mode: UsageDisplayMode
    @Environment(\.appTheme) private var theme
    @Environment(\.popoverTextSize) private var textSize

    var body: some View {
        let reading = Self.reading(login, mode: mode)
        HStack(spacing: 10) {
            Text(name).ayFont(11.5).foregroundStyle(theme.textSecondary)
                .lineLimit(1).truncationMode(.middle).help(fullName)
                .frame(width: textSize.scaled(columns.name), alignment: .leading)
            if let reading {
                Group {
                    AyBlockBar(percent: reading.blocks, fill: theme.barColor(for: reading.status))
                        .opacity(reading.blocks == nil ? 0 : 1)
                    Text(reading.value).ayNumber(12, .semibold)
                        .foregroundStyle(theme.statusWords(for: reading.status))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: textSize.scaled(columns.value), alignment: .trailing)
                    Text(when(reading)).ayFont(10.5)
                        .foregroundStyle(runsOutEarly(reading) ? theme.statusWords(for: reading.status) : theme.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: textSize.scaled(92), alignment: .trailing)
                }
                .opacity(login.state.failed ? 0.55 : 1)
            } else {
                Spacer(minLength: 0)
                Text(missing).ayFont(10.5)
                    .foregroundStyle(login.state.failed ? theme.errorColor : theme.textTertiary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.map { "\(name), \($0.spoken)" } ?? "\(name): \(missing)")
        .help(reading.map { [$0.longLabel, $0.longOutlook, $0.longReset].compactMap { $0 }.joined(separator: "\n") } ?? "")
    }

    static func reading(_ login: OverviewCard.Login, mode: UsageDisplayMode) -> QuotaReading? {
        guard let usage = login.snapshot else { return nil }
        // a limit on one model doesn't stop the account, so it counts last
        let oneModel = usage.quotas.filter { if case .modelSpecific = $0.quotaType { true } else { false } }
        let whole = usage.hiding(Set(oneModel.map(\.quotaType.quotaKey)))
        if let first = whole.worstQuota(under: login.policy) ?? usage.worstQuota(under: login.policy) { return QuotaReading(first, mode: mode, policy: login.policy) }
        return usage.costUsage.map { QuotaReading($0, policy: login.policy) }
    }

    /// A limit that is gone already has only its reset to tell
    private func runsOutEarly(_ reading: QuotaReading) -> Bool { reading.isUrgent && reading.status != .depleted }

    private func when(_ reading: QuotaReading) -> String {
        (runsOutEarly(reading) ? reading.outlook : reading.reset ?? reading.outlook) ?? ""
    }

    private var missing: String {
        if login.state.needsSetup { return "not set up" }
        if login.state.isSyncing { return "getting the numbers" }
        return login.state.failed ? "no numbers" : "no numbers yet"
    }
}
