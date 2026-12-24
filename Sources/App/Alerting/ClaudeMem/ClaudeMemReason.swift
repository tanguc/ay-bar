// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI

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
    /// Whether the page's numbers already show it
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
