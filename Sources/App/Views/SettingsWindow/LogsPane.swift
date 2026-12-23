import AppKit
import SwiftUI
import Infrastructure

/// Logs: the end of the app's log file, newest first.
struct LogsPane: View {
    /// The most rows drawn; the file has the rest
    private static let most = 500

    @Environment(\.appTheme) private var theme
    @State private var lines: [LogLine]
    @State private var level: LogLine.Level?
    @State private var filter = ""
    private let file: URL

    init(file: URL = AppLog.logFileURL) {
        self.file = file
        _lines = State(initialValue: LogLine.parse(LogLine.tail(of: file)))
    }

    private var shown: [LogLine] {
        let words = filter.trimmingCharacters(in: .whitespaces)
        return Array(lines.reversed().lazy
            .filter { level == nil || $0.level == level }
            .filter { words.isEmpty || $0.text.localizedCaseInsensitiveContains(words) }
            .prefix(Self.most))
    }

    var body: some View {
        let shown = shown
        SettingsPane(title: "Logs", subtitle: "What ay-bar did and what failed.") {
            HStack(spacing: 8) {
                AySegmentedControl(options: [nil] + LogLine.Level.allCases.map(Optional.some), label: name, selection: $level, fontSize: 12)
                    .fixedSize()
                    .accessibilityLabel("Level")
                SettingsTextField(placeholder: "Filter", text: $filter, height: 24, label: "Filter the log")
                    .frame(maxWidth: 180)
                Spacer(minLength: 0)
                AyIconButton(icon: "arrow.clockwise", label: "Read the log again", size: 24, action: read)
                SettingsCopyButton(label: "Copy the lines shown") { shown.reversed().map(\.text).joined(separator: "\n") }
                AyButton("Show in Finder", height: 24) { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            }

            if shown.isEmpty {
                SettingsCard { SettingsNote(lines.isEmpty ? "The log is empty." : "No line matches.") }
            } else {
                SettingsTable(columns: [.init(title: "Time", share: 0.15), .init(title: "Level", share: 0.12),
                                        .init(title: "Message", share: 0.73)], rows: shown) { line, column in
                    switch column {
                    case 0:
                        Text(time(line)).ayNumber(11.5).foregroundStyle(theme.textSecondary)
                    case 1:
                        Text(word(line.level)).ayFont(11.5, line.level == .info ? .regular : .semibold).foregroundStyle(color(line.level))
                    default:
                        Text(AppSettings.shared.shown(line.message))
                            .ayNumber(11.5)
                            .lineLimit(6)
                            .textSelection(.enabled)
                            .help(line.category)
                    }
                }
                .settingsItem(.log)
            }

            SettingsGroup {
                SettingsRow(.openLog, subtitle: "~/Library/Logs/AyBar/AyBar.log. It starts over at 5 MB.") {
                    AyButton("Open", height: 24) { NSWorkspace.shared.open(file) }
                        .accessibilityLabel("Open the log file")
                }
            }
        }
    }

    private func read() { lines = LogLine.parse(LogLine.tail(of: file)) }

    private func name(_ level: LogLine.Level?) -> String {
        switch level {
        case nil: "All"
        case .info: "Info"
        case .warning: "Warnings"
        case .error: "Errors"
        }
    }

    private func word(_ level: LogLine.Level) -> String {
        switch level {
        case .info: "Info"
        case .warning: "Warning"
        case .error: "Error"
        }
    }

    private func color(_ level: LogLine.Level) -> Color {
        switch level {
        case .info: theme.textTertiary
        case .warning: theme.statusWarning
        case .error: theme.errorColor
        }
    }

    /// The time, with its day when that isn't today
    private func time(_ line: LogLine) -> String {
        guard let date = line.date else { return "" }
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).second(.twoDigits))
        return Calendar.current.isDateInToday(date) ? time : date.formatted(.dateTime.day().month(.abbreviated)) + "\n" + time
    }
}
