import SwiftUI
import Domain

/// fork: claude-mem's page, opened from its line in Quotas
struct ClaudeMemDetail: View {
    let back: () -> Void
    @Environment(ClaudeMemWatch.self) private var watch

    var body: some View {
        ClaudeMemPage(state: watch.state, back: back)
    }
}

struct ClaudeMemPage: View {
    let state: ClaudeMemState
    let back: () -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                AyButton("Quotas", icon: "chevron.left", kind: .outlined, action: back)
                Spacer(minLength: 0)
                Text("App using Claude accounts").ayFont(11).foregroundStyle(theme.textTertiary)
            }
            .padding(.horizontal, AySize.sectionPadding.width)
            .padding(.vertical, 10)
            switch state {
            case .absent:
                section { ModelsNote("claude-mem is not installed on this Mac, or its switch is off in Settings.") }
            case .unreachable(let since):
                section {
                    title(.unreachable, uptime: nil)
                    ClaudeMemReason(text: ClaudeMemWords.unreachable(since: since), level: .critical)
                }
            case .answering(let reading):
                section {
                    title(reading.health, uptime: reading.metrics?.uptimeSec)
                    ForEach(Array(reading.health.reasons.filter { !$0.hasColumn }.enumerated()), id: \.offset) { _, reason in
                        ClaudeMemReason(text: ClaudeMemWords.reason(reason), level: reason.level)
                    }
                    cards(reading)
                }
                models(reading.lastDay)
                details(reading)
            }
        }
    }

    private func section(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(.horizontal, AySize.sectionPadding.width)
            .padding(.vertical, AySize.sectionPadding.height)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { AyDivider() }
    }

    private func title(_ health: ClaudeMemHealth, uptime: Double?) -> some View {
        HStack(spacing: 8) {
            AyDot(color: health.level == .ok ? theme.dotHealthy : theme.color(health.level))
            Text("claude-mem").ayFont(17, .semibold).foregroundStyle(theme.textPrimary).accessibilityAddTraits(.isHeader)
            Text(ClaudeMemWords.level(health)).ayFont(11, .semibold)
                .foregroundStyle(health.level == .ok ? theme.textSecondary : theme.words(health.level))
            Spacer(minLength: 0)
            if let uptime {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Up").ayFont(11).foregroundStyle(theme.textTertiary)
                    Text(ClaudeMemWords.age(uptime)).ayNumber(11).foregroundStyle(theme.textSecondary)
                }
            }
        }
    }

    // MARK: - The four numbers

    private func cards(_ reading: ClaudeMemReading) -> some View {
        let hour = reading.lastHour, day = reading.lastDay, totals = reading.lastHour.totals
        let errorLevel = reading.health.reasons.first { if case .highErrorRate = $0 { true } else { false } }?.level
        let fallback = hour.fallbackShare ?? 0
        let model = reading.metrics?.latency(.llmCall)?.p95Ms
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                card("Errors", ClaudeMemWords.rate(totals.errorRate ?? 0), "last hour", share: totals.errorRate ?? 0,
                     level: errorLevel, "\(UsageFormat.whole(totals.errors)) of \(UsageFormat.whole(totals.requests)) failed",
                     day?.totals.errorRate.map { "\(ClaudeMemWords.rate($0)) in 24h" })
                card("Fallback", ClaudeMemWords.percent(fallback), "last hour", share: fallback,
                     level: fallback > ClaudeMemThresholds.maxFallbackShare ? .warning : nil,
                     "\(UsageFormat.whole(hour.fallbackRequests)) of \(UsageFormat.whole(totals.requests)) served by backup",
                     ClaudeMemWords.mostlyServedBy(hour))
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                card("Average time", totals.avgLatencyMs.map(ClaudeMemWords.latency) ?? "-", "last hour",
                     model.map { "Model p95 \(ClaudeMemWords.latency($0))" },
                     day?.totals.avgLatencyMs.map { "\(ClaudeMemWords.latency($0)) in 24h" })
                if let metrics = reading.metrics {
                    card("Held", UsageFormat.whole(metrics.queue.held), metrics.queue.held == 1 ? "item" : "items",
                         ClaudeMemWords.queue(metrics.queue),
                         metrics.chroma.isDisabled ? nil : "\(UsageFormat.whole(metrics.chroma.pendingRows)) pending in Chroma")
                } else {
                    card("Requests", UsageFormat.whole(totals.requests), "last hour", nil,
                         day.map { "\(UsageFormat.whole($0.totals.requests)) in 24h" })
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(_ label: String, _ number: String, _ unit: String, share: Double? = nil,
                      level: ClaudeMemHealth.Level? = nil, _ first: String?, _ second: String?) -> some View {
        return VStack(alignment: .leading, spacing: 8) {
            Text(label).ayFont(11).foregroundStyle(theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(number).ayNumber(22, .semibold).foregroundStyle(theme.textPrimary)
                Text(unit).ayFont(11).foregroundStyle(theme.textTertiary)
            }
            if let share { AyBlockBar(percent: share * 100, count: 20, height: 10, gap: 2, fill: level.map { theme.color($0) } ?? theme.healthyBar) }
            VStack(alignment: .leading, spacing: 2) {
                if let first { Text(first).ayFont(11, .semibold).foregroundStyle(level.map { theme.words($0) } ?? theme.textPrimary) }
                if let second { Text(second).ayFont(11).foregroundStyle(theme.textTertiary) }
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, AySize.cardPadding.width)
        .padding(.vertical, AySize.cardPadding.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ayCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Models and details

    /// The worker counts by model, not by account
    @ViewBuilder
    private func models(_ day: ClaudeMemUsage?) -> some View {
        let used = (day?.byModel ?? []).filter { $0.requests > 0 }.sorted { $0.requests > $1.requests }
        let all = used.reduce(0) { $0 + $1.requests }
        let rest = used.dropFirst(ModelTop.count)
        let rows = used.prefix(ModelTop.count).map { (name: ModelName.short(ClaudeMemWords.name($0)), requests: $0.requests) }
            + (rest.isEmpty ? [] : [(name: "Other, \(rest.count) \(rest.count == 1 ? "model" : "models")", requests: rest.reduce(0) { $0 + $1.requests })])
        if !used.isEmpty {
            AySection(title: "Models it uses", note: "Requests, 24h") {
                VStack(spacing: 10) {
                    ForEach(rows, id: \.name) { model in
                        let share = Double(model.requests) / Double(all)
                        VStack(spacing: 5) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(model.name).ayFont(12).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                Text(UsageFormat.whole(model.requests)).ayNumber(12, .semibold)
                                Text(ClaudeMemWords.percent(share)).ayNumber(11).foregroundStyle(theme.textTertiary)
                                    .frame(minWidth: 36, alignment: .trailing)
                            }
                            .foregroundStyle(theme.textPrimary)
                            AyBlockBar(percent: share * 100, count: 20, gap: 2, fill: theme.healthyBar)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func details(_ reading: ClaudeMemReading) -> some View {
        let day = reading.lastDay, metrics = reading.metrics
        let rows: [(String, String)] = [
            ("Purposes", day.flatMap { ClaudeMemWords.purposes($0.byPurpose) }),
            ("Errors", day.flatMap { ClaudeMemWords.errorBreakdown($0.totals) }),
            ("Tokens", day.map { ClaudeMemWords.tokenLine($0.totals) }),
            ("Chroma", metrics.map { ClaudeMemWords.chroma($0.chroma) }),
            ("Other p95", metrics.flatMap(ClaudeMemWords.otherP95)),
            ("Gateway", reading.gatewayShare.map(ClaudeMemWords.gatewayShare)),
        ].compactMap { label, value in value.map { (label, $0) } }
        return Group {
            if !rows.isEmpty {
                AySection(title: "Details", note: day == nil ? "" : "24h") {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            if index > 0 { AyDivider() }
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(row.0).foregroundStyle(theme.textTertiary).frame(width: 84, alignment: .leading)
                                Text(row.1).foregroundStyle(theme.textPrimary).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .ayFont(11.5)
                            .padding(.vertical, 6)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }
}
