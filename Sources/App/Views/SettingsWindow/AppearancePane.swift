import SwiftUI
import Domain
import Infrastructure

/// Appearance: the theme, themes of your own, the popover's text and the
/// status colours.
struct AppearancePane: View {
    @State private var settings = AppSettings.shared

    private var current: (any AppThemeProvider)? { ThemeRegistry.shared.theme(for: settings.themeMode) }
    private var imported: [any AppThemeProvider] {
        ThemeRegistry.shared.allThemes.filter { ThemeRegistry.shared.isImported(id: $0.id) }
    }

    var body: some View {
        SettingsPane(title: "Appearance", subtitle: "Theme presets, text and status colors.") {
            VStack(alignment: .leading, spacing: 8) {
                SettingsGroupTitle(title: SettingsItem.theme.title,
                                   subtitle: "It changes the popover, the menu bar and this window.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(ThemeRegistry.shared.allThemes, id: \.id) { choice in
                        ThemeCard(choice: choice, isSelected: settings.themeMode == choice.id) {
                            settings.themeMode = choice.id
                        }
                    }
                }
            }
            .settingsItem(.theme)

            // a theme with fonts or a runner of its own lets the person keep its look without them
            if let current, current.textStyleName != nil || current.runner != nil {
                SettingsGroup {
                    if let styleName = current.textStyleName {
                        SettingsChoice(.textStyle, subtitle: "\(styleName) uses the theme's own fonts. Classic keeps the look in normal ones.",
                                       options: ThemeTextStyle.allCases, selection: $settings.themeTextStyle) {
                            $0 == .themed ? styleName : "Classic"
                        }
                    }
                    if current.runner != nil {
                        SettingsToggle(.runner, subtitle: "It runs when a quota is low and jumps for a coin after each refresh.",
                                       isOn: $settings.themeRunnerShown)
                    }
                }
            }

            SettingsGroup("Popover") {
                SettingsRow(.popoverTitle, subtitle: "The name at its top. Leave it empty for \(PopoverTitle.productName).") {
                    SettingsTextField(placeholder: PopoverTitle.productName, text: Binding(
                        get: { settings.popoverTitle.typed },
                        set: { settings.popoverTitle = PopoverTitle($0) }
                    ), height: 24, label: SettingsItem.popoverTitle.title)
                    .frame(width: 160)
                    if !settings.popoverTitle.isDefault {
                        AyButton("Reset", height: 24) { settings.popoverTitle = PopoverTitle("") }
                    }
                }
                SettingsChoice(.popoverTextSize, subtitle: "Scales every label. The popover widens to fit.",
                               options: PopoverTextSize.allCases, selection: $settings.popoverTextSize) { $0.displayLabel }
            }

            SettingsGroup("Status colors", subtitle: "They follow the theme unless you pick your own.") {
                if !settings.statusColorOverrides.isEmpty {
                    AyButton("Reset all", height: 24) { settings.resetStatusColors() }
                }
            } content: {
                SettingsToggle(.highContrast, subtitle: "A palette that reads clearly on light and dark menu bars.",
                               isOn: $settings.highContrastEnabled)
                ForEach([QuotaStatus.healthy, .warning, .critical, .depleted], id: \.self) { status in
                    StatusColorRow(status: status, settings: settings)
                }
            }

            SettingsGroup("Your own theme") {
                ThemeImportRow()
                if imported.isEmpty {
                    SettingsRow(.importedThemes, subtitle: "None yet. An imported theme shows up next to the presets.") {}
                } else {
                    ForEach(imported, id: \.id) { choice in
                        SettingsRow(title: choice.displayName, subtitle: "Imported") {
                            AyButton("Remove", kind: .destructive, height: 24) {
                                ThemeRegistry.shared.removeImportedTheme(id: choice.id)
                            }
                            .accessibilityLabel("Remove \(choice.displayName)")
                        }
                    }
                }
            }
        }
    }
}

/// A theme to pick: a small popover drawn in its own colours, its name and
/// what it is.
private struct ThemeCard: View {
    let choice: any AppThemeProvider
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var isHovering = false

    private var isDefault: Bool { choice.id == ThemeRegistry.defaultThemeId }

    private var note: String {
        switch (isDefault, isSelected) {
        case (true, true): "Default, in use"
        case (true, false): "Default"
        case (false, true): "In use"
        case (false, false): ThemeRegistry.shared.isImported(id: choice.id) ? "Imported" : "Preset"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ThemePreview(choice: choice).frame(height: 82)
                VStack(alignment: .leading, spacing: 1) {
                    Text(choice.displayName)
                        .ayFont(12.5, .semibold)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let subtitle = choice.subtitle {
                        Text(subtitle)
                            .ayFont(11)
                            .foregroundStyle(theme.textTertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Text(note)
                        .ayFont(10.5, isSelected ? .semibold : .regular)
                        .foregroundStyle(isSelected ? theme.accentPrimary : theme.textTertiary)
                }
                .padding(.horizontal, 2)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ayCard(radius: AySize.settingsCardRadius, isRaised: isHovering && !isSelected)
            .overlay(RoundedRectangle(cornerRadius: AySize.settingsCardRadius)
                .strokeBorder(isSelected ? theme.accentPrimary : .clear, lineWidth: 2))
            .contentShape(.rect)
        }
        .ayButtonStyle(radius: AySize.settingsCardRadius)
        .onHover { isHovering = $0 }
        .help(choice.displayName)
        .accessibilityLabel("\(choice.displayName) theme, \(note)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A theme in small: its background, a chosen tab, a card and two bars.
private struct ThemePreview: View {
    let choice: any AppThemeProvider

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 2).fill(choice.accentGradient).frame(width: 26, height: 7)
                RoundedRectangle(cornerRadius: 2).fill(choice.cardGradient).frame(width: 22, height: 7)
                RoundedRectangle(cornerRadius: 2).fill(choice.cardGradient).frame(width: 22, height: 7)
            }
            VStack(spacing: 3) {
                Spacer(minLength: 0)
                bar(filled: 4, choice.statusWarning)
                bar(filled: 7, choice.statusHealthy)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 4).fill(choice.cardGradient))
            .overlay(RoundedRectangle(cornerRadius: 4)
                .strokeBorder(choice.isOutlined ? choice.glassBorder : .clear, lineWidth: min(choice.cardBorderWidth, 2)))
        }
        .padding(8)
        .background(choice.backgroundGradient)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(choice.glassBorder, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func bar(filled: Int, _ color: Color) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1).fill(index < filled ? color : choice.blockEmpty)
            }
        }
        .frame(height: 5)
    }
}

/// One status: where it starts, and its colour. A colour of your own has a
/// button that gives the theme's back.
private struct StatusColorRow: View {
    let status: QuotaStatus
    let settings: AppSettings

    @Environment(\.appTheme) private var theme

    var body: some View {
        SettingsRow(item, subtitle: subtitle) {
            HStack(spacing: 8) {
                if settings.statusColorOverrides[status] != nil {
                    AyButton("Use the theme's", height: 24) { settings.setStatusColorOverride(nil, for: status) }
                        .accessibilityLabel("Use the theme's color for \(name)")
                }
                ColorPicker("", selection: picked, supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel("\(name) color")
            }
        }
    }

    /// Setting always writes an override; ColorPicker only sets on a real change.
    private var picked: Binding<Color> {
        Binding(
            get: { settings.statusColorOverrides[status].map { Color($0) } ?? theme.statusColor(for: status) },
            set: { settings.setStatusColorOverride($0.rgbColorValue, for: status) }
        )
    }

    private var item: SettingsItem {
        switch status {
        case .healthy: .healthyColor
        case .warning: .warningColor
        case .critical: .criticalColor
        case .depleted: .depletedColor
        }
    }

    private var name: String { item.title }

    private var subtitle: String {
        let levels = settings.statusLevels
        return switch status {
        case .healthy: "\(levels.warning)% left or more"
        case .warning: "\(levels.critical)% to \(levels.warning)% left"
        case .critical: "Under \(levels.critical)% left"
        case .depleted: "Nothing left"
        }
    }
}
