// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain
import Infrastructure

/// Notify: where low starts, and what this Mac shows a notification for.
struct NotifyPane: View {
    @Environment(QuotaAlerts.self) private var alerts
    @State private var settings = AppSettings.shared
    @State private var choices = NotificationChoices.shared

    var body: some View {
        SettingsPane(title: "Notify", subtitle: "When ay-bar sends a macOS notification.") {
            SettingsGroup("Thresholds", subtitle: "The same scale colors the bars, the menu bar and the banners.") {
                ThresholdScale(levels: settings.statusLevels)
                SettingsRow(.warningLevel, subtitle: "Amber when a quota drops below this.") {
                    LevelField(percent: settings.statusLevels.warning, label: "Warning threshold") {
                        settings.statusLevels = StatusLevels(warning: $0, critical: settings.statusLevels.critical)
                    }
                }
                SettingsRow(.criticalLevel, subtitle: "Orange when a quota drops below this. It stays under the warning level.") {
                    LevelField(percent: settings.statusLevels.critical, label: "Critical threshold") {
                        settings.statusLevels = StatusLevels(warning: settings.statusLevels.warning, critical: $0)
                    }
                }
                SettingsToggle(.depletedAlert, subtitle: "Notify when a quota reaches 0%.", isOn: choice(.depleted))
            }

            SettingsGroup("Also notify") {
                SettingsToggle(.paceAlert,
                               subtitle: "Colors follow the forecast too: a quota turns low when it would run out before it refills.",
                               isOn: $settings.burnRateWarningEnabled)
                SettingsToggle(.brokenLoginAlert, subtitle: "Includes the fix command.", isOn: choice(.loginBroken))
                SettingsToggle(.loginWorksAlert, isOn: choice(.loginWorksAgain))
                SettingsToggle(.sessionWaitsAlert,
                               subtitle: settings.hook.isHookEnabled() ? nil : "Needs the Claude Code hooks, in Hooks.",
                               isOn: choice(.sessionWaiting))
            }

            SettingsGroup {
                OwnPercentages(alerts: alerts)
            }
        }
    }

    private func choice(_ event: NotificationChoices.Event) -> Binding<Bool> {
        Binding(get: { choices.isOn(event) }, set: { choices.set(event, $0) })
    }
}

/// The whole range from empty to full, in the colours of the levels.
private struct ThresholdScale: View {
    let levels: StatusLevels
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { space in
                let width = space.size.width
                HStack(spacing: 0) {
                    theme.statusCritical.frame(width: width * CGFloat(levels.critical) / 100)
                    theme.statusWarning.frame(width: width * CGFloat(levels.warning - levels.critical) / 100)
                    theme.statusHealthy
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .frame(height: 8)

            GeometryReader { space in
                ZStack(alignment: .topLeading) {
                    ForEach(marks, id: \.self) { mark in
                        Text("\(mark)%")
                            .fixedSize()
                            .alignmentGuide(.leading) { -offset(mark, of: $0.width, in: space.size.width) }
                    }
                    Text("100% left")
                        .fixedSize()
                        .alignmentGuide(.leading) { $0.width - space.size.width }
                }
            }
            .frame(height: 13)
            .ayNumber(10.5)
            .foregroundStyle(theme.textTertiary)
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 14, trailing: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Critical under \(levels.critical)% left, warning under \(levels.warning)% left")
    }

    /// Levels too close together to print both keep the warning one.
    private var marks: [Int] {
        [0, levels.critical, levels.warning].filter { mark in
            switch mark {
            case levels.warning: levels.warning >= 5 && levels.warning <= 84
            case levels.critical: levels.critical >= 5 && levels.warning - levels.critical >= 5 && levels.critical <= 84
            default: true
            }
        }
    }

    private func offset(_ mark: Int, of label: CGFloat, in width: CGFloat) -> CGFloat {
        mark == 0 ? 0 : width * CGFloat(mark) / 100 - label / 2
    }
}

/// A percentage left to type. Return or leaving the field keeps it; anything
/// that is no whole percent puts the last one back.
private struct LevelField: View {
    let percent: Int
    let label: String
    let keep: (Int) -> Void

    @Environment(\.appTheme) private var theme
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            SettingsTextField(placeholder: "\(percent)%", text: $text, isMono: true, height: 24, label: label)
                .frame(width: 64)
                .focused($isFocused)
                .onSubmit(commit)
            Text("left").ayFont(12).foregroundStyle(theme.textTertiary)
        }
        .onAppear { text = "\(percent)%" }
        .onChange(of: percent) { text = "\(percent)%" }
        .onChange(of: isFocused) { _, isFocused in if !isFocused { commit() } }
        .onDisappear(perform: commit)
    }

    private func commit() {
        if let typed = StatusLevels.typed(text), typed != percent { keep(typed) }
        text = "\(percent)%"
    }
}

extension StatusLevels {
    /// `25` or `25%`, as a person types a level; `nil` for anything else.
    static func typed(_ text: String) -> Int? {
        let digits = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let percent = Int(digits), (1...99).contains(percent) else { return nil }
        return percent
    }
}

/// The person's own percentages, beside the levels ay-bar already tells.
private struct OwnPercentages: View {
    let alerts: QuotaAlerts
    @Environment(\.appTheme) private var theme
    @State private var entry = ""
    @State private var refusal: String?

    private var isFull: Bool { alerts.percents.count >= QuotaAlerts.most }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(.ownPercentages, subtitle: "Tells you once when an account falls below one of these, up to \(QuotaAlerts.most).") {
                HStack(spacing: 8) {
                    SettingsTextField(placeholder: "35%", text: $entry, isMono: true, height: 24, label: "A percentage to add")
                        .frame(width: 64)
                        .onSubmit(add)
                    AyButton("Add", height: 24, action: add).disabled(isFull || entry.isEmpty)
                        .accessibilityLabel("Add this percentage")
                }
            }
            if !alerts.percents.isEmpty || refusal != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if let refusal { SettingsNote(refusal, tone: .warning) }
                    SettingsFlow(spacing: 6) {
                        ForEach(alerts.percents, id: \.self) { percent in
                            AyButton("\(percent)%", icon: "xmark", height: 24) {
                                alerts.remove(percent)
                                refusal = nil
                            }
                            .help("Remove \(percent)%")
                            .accessibilityLabel("Remove \(percent)%")
                        }
                    }
                }
                .padding(.horizontal, AySize.rowPadding.width)
                .padding(.bottom, AySize.rowPadding.height)
            }
        }
    }

    private func add() {
        do {
            try alerts.add(entry)
            entry = ""
            refusal = nil
        } catch {
            refusal = error.errorDescription
        }
    }
}
