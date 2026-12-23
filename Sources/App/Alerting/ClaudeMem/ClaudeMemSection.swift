import SwiftUI

/// fork: claude-mem in Quotas: one line while it works, a card with the four
/// numbers that say what is wrong when it does not. A click opens its page.
/// Nothing when claude-mem is not installed
struct ClaudeMemSection: View {
    let open: () -> Void
    @Environment(ClaudeMemWatch.self) private var watch

    var body: some View {
        if watch.state != .absent {
            AySection(title: "Apps using these accounts", note: "Last hour") {
                ClaudeMemRow(state: watch.state, open: open)
            }
        }
    }
}

struct ClaudeMemRow: View {
    let state: ClaudeMemState
    let open: () -> Void
    @Environment(\.appTheme) private var theme
    @State private var isHovering = false

    var body: some View {
        if let health = state.health {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 9) {
                    title(health)
                    if health.level != .ok { problem(health) }
                }
                .padding(.horizontal, AySize.cardPadding.width)
                .padding(.vertical, AySize.cardPadding.height)
                .ayCard(border: health.level == .ok ? nil : theme.color(health.level).opacity(0.55), isRaised: isHovering)
                .contentShape(.rect)
            }
            .ayButtonStyle(radius: AySize.cardRadius)
            .onHover { isHovering = $0 }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens claude-mem's page")
        }
    }

    private func title(_ health: ClaudeMemHealth) -> some View {
        HStack(spacing: 8) {
            AyDot(color: health.level == .ok ? theme.dotHealthy : theme.color(health.level))
            Text("claude-mem").ayFont(13, .semibold).foregroundStyle(theme.textPrimary)
            Text(ClaudeMemWords.level(health))
                .ayFont(11, health.level == .ok ? .regular : .semibold)
                .foregroundStyle(health.level == .ok ? theme.textSecondary : theme.words(health.level))
            Spacer(minLength: 0)
            if health.level == .ok, case .answering(let reading) = state { traffic(reading.lastHour.totals) }
            Image(systemName: "chevron.right").ayFont(10, .medium).foregroundStyle(theme.textSecondary).accessibilityHidden(true)
        }
        .lineLimit(1)
    }

    private func traffic(_ totals: ClaudeMemUsage.Group) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(UsageFormat.whole(totals.requests)).ayNumber(11.5, .semibold).foregroundStyle(theme.textPrimary)
            if let rate = totals.errorRate {
                Text("requests,").ayFont(11)
                Text(ClaudeMemWords.rate(rate)).ayNumber(11.5, .semibold).foregroundStyle(theme.textPrimary)
                Text("errors").ayFont(11)
            } else {
                Text("requests").ayFont(11)
            }
        }
        .foregroundStyle(theme.textTertiary)
    }

    @ViewBuilder
    private func problem(_ health: ClaudeMemHealth) -> some View {
        switch state {
        case .absent: EmptyView()
        case .unreachable(let since):
            ClaudeMemSilence(since: since)
        case .answering(let reading):
            // the columns already say these two
            ForEach(Array(health.reasons.filter { !$0.hasColumn }.enumerated()), id: \.offset) { _, reason in
                ClaudeMemReason(text: ClaudeMemWords.reason(reason), level: reason.level)
            }
            columns(reading)
        }
    }

    private func columns(_ reading: ClaudeMemReading) -> some View {
        let hour = reading.lastHour, day = reading.lastDay
        let error = hour.totals.errorRate ?? 0, fallback = hour.fallbackShare ?? 0
        let errorLevel = reading.health.reasons.first { if case .highErrorRate = $0 { true } else { false } }?.level
        let fallbackIsHigh = fallback > ClaudeMemThresholds.maxFallbackShare
        return HStack(alignment: .top, spacing: 11) {
            column("Errors", ClaudeMemWords.rate(error), share: error, level: errorLevel,
                   words: errorLevel == nil ? "normal" : "high",
                   note: day?.totals.errorRate.map { "\(ClaudeMemWords.rate($0)) in 24h" })
            column("Fallback", ClaudeMemWords.percent(fallback), share: fallback, level: fallbackIsHigh ? .warning : nil,
                   words: fallback > 0 ? "in use" : "not used",
                   note: fallback > 0 ? "\(UsageFormat.whole(hour.fallbackRequests)) requests" : nil)
            column("Average", hour.totals.avgLatencyMs.map(ClaudeMemWords.latency) ?? "-", words: "per request",
                   note: day?.totals.avgLatencyMs.map { "\(ClaudeMemWords.latency($0)) in 24h" })
            column("Requests", UsageFormat.whole(hour.totals.requests), words: "last hour",
                   note: day.map { "\(UsageFormat.whole($0.totals.requests)) in 24h" })
        }
    }

    private func column(_ label: String, _ number: String, share: Double? = nil, level: ClaudeMemHealth.Level? = nil,
                        words: String, note: String?) -> some View {
        let tone = level.map { theme.words($0) }
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).ayFont(10.5).foregroundStyle(theme.textTertiary)
            Text(number).ayNumber(12, .semibold).foregroundStyle(tone ?? theme.textPrimary)
            if let share {
                AyBlockBar(percent: share * 100, fill: level.map { theme.color($0) } ?? theme.healthyBar)
            } else {
                Color.clear.frame(height: AySize.blockHeight)
            }
            Text(words).ayFont(10.5, tone == nil ? .regular : .semibold).foregroundStyle(tone ?? theme.textTertiary)
            if let note { Text(note).ayFont(10.5).foregroundStyle(theme.textTertiary) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Since when it hasn't answered, under a title that says so
struct ClaudeMemSilence: View {
    let since: Date
    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(ClaudeMemWords.unreachable(since: since)).ayFont(11).foregroundStyle(theme.words(.critical))
    }
}

/// One reason claude-mem is not fine, with a sign beside its colour
struct ClaudeMemReason: View {
    let text: String
    let level: ClaudeMemHealth.Level
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: level == .critical ? "exclamationmark.triangle.fill" : "exclamationmark.circle")
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .ayFont(11, .semibold)
        .foregroundStyle(theme.words(level))
    }
}

extension AppThemeProvider {
    func color(_ level: ClaudeMemHealth.Level) -> Color {
        switch level {
        case .ok: statusHealthy
        case .warning: statusWarning
        case .critical: errorColor
        }
    }

    func words(_ level: ClaudeMemHealth.Level) -> Color {
        switch level {
        case .ok: statusWords(for: .healthy)
        case .warning: statusWords(for: .warning)
        // the light themes write in a darker red than their dots
        case .critical: errorColor == statusCritical ? statusWords(for: .critical) : errorColor
        }
    }
}

extension ClaudeMemHealth.Reason {
    /// Whether the row's or the page's numbers already show it
    var hasColumn: Bool {
        switch self {
        case .highErrorRate, .fallbackEndpoint: true
        default: false
        }
    }
}

extension ClaudeMemUsage {
    var fallbackRequests: Int { fallbackEndpoints.reduce(0) { $0 + $1.requests } }
}
