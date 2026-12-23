import AppKit
import SwiftUI

// The layout every pane shares: a title, then titled cards of rows. Colours,
// buttons, switches and segments are the app's own parts (Views/Components).

/// The setting a search result leads to: its row scrolls into view and is
/// marked until the person goes elsewhere.
private struct SettingsTargetKey: EnvironmentKey {
    static let defaultValue: SettingsItem? = nil
}

extension EnvironmentValues {
    var settingsTarget: SettingsItem? {
        get { self[SettingsTargetKey.self] }
        set { self[SettingsTargetKey.self] = newValue }
    }
}

/// A pane that scrolls: its title, its subtitle and its cards.
struct SettingsPane<Content: View, Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    @Environment(\.settingsTarget) private var target

    init(title: String, subtitle: String, @ViewBuilder actions: () -> Actions = { EmptyView() },
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.actions = actions()
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 20) {
                    SettingsPaneHeader(title: title, subtitle: subtitle) { actions }
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ayEdgeFade()
            .onAppear { show(target, with: proxy) }
            .onChange(of: target) { _, target in show(target, with: proxy) }
        }
    }

    private func show(_ target: SettingsItem?, with proxy: ScrollViewProxy) {
        guard let target else { return }
        // the pane has to be laid out before it can scroll
        Task { proxy.scrollTo(target, anchor: .center) }
    }
}

struct SettingsPaneHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .ayFont(22, .semibold)
                    .foregroundStyle(theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .ayFont(13)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            actions
        }
    }
}

/// A titled card. Each view in it is one row, and a line parts two rows.
struct SettingsGroup<Content: View, Trailing: View>: View {
    var title: String?
    var subtitle: String?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    @Environment(\.appTheme) private var theme

    init(_ title: String? = nil, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if title != nil || subtitle != nil {
                HStack(alignment: .bottom, spacing: 12) {
                    SettingsGroupTitle(title: title, subtitle: subtitle)
                    Spacer(minLength: 0)
                    trailing
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { AyDivider() }
                        row
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: AySize.settingsCardRadius))
            .ayCard(radius: AySize.settingsCardRadius)
        }
    }
}

struct SettingsGroupTitle: View {
    var title: String?
    var subtitle: String?

    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .ayFont(13, .semibold)
                    .foregroundStyle(theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            if let subtitle {
                Text(subtitle)
                    .ayFont(11.5)
                    .foregroundStyle(theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A card with its own layout inside, padded like a row.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ayCard(radius: AySize.settingsCardRadius)
    }
}

/// One setting: its name and a line about it on the left, its control on the
/// right. Several stack in a `SettingsGroup`.
struct SettingsRow<Trailing: View>: View {
    let title: String
    var subtitle: String?
    private let item: SettingsItem?
    @ViewBuilder let trailing: Trailing

    @Environment(\.appTheme) private var theme

    init(_ item: SettingsItem, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = item.title
        self.subtitle = subtitle
        self.item = item
        self.trailing = trailing()
    }

    init(title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.item = nil
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .ayFont(13, .medium)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .ayFont(11.5)
                        .foregroundStyle(theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, AySize.rowPadding.width)
        .padding(.vertical, AySize.rowPadding.height)
        .settingsItem(item)
    }
}

/// A setting that is on or off.
struct SettingsToggle: View {
    let item: SettingsItem
    var subtitle: String?
    @Binding var isOn: Bool

    init(_ item: SettingsItem, subtitle: String? = nil, isOn: Binding<Bool>) {
        self.item = item
        self.subtitle = subtitle
        self._isOn = isOn
    }

    var body: some View {
        SettingsRow(item, subtitle: subtitle) { AySwitch(item.title, isOn: $isOn) }
    }
}

/// A setting with a few choices.
struct SettingsChoice<Option: Hashable>: View {
    let item: SettingsItem
    var subtitle: String?
    let options: [Option]
    let label: (Option) -> String
    @Binding var selection: Option

    init(_ item: SettingsItem, subtitle: String? = nil, options: [Option], selection: Binding<Option>,
         label: @escaping (Option) -> String) {
        self.item = item
        self.subtitle = subtitle
        self.options = options
        self.label = label
        self._selection = selection
    }

    var body: some View {
        SettingsRow(item, subtitle: subtitle) {
            AySegmentedControl(options: options, label: label, selection: $selection, isOnCard: true, fontSize: 12)
                .fixedSize()
                .accessibilityLabel(item.title)
        }
    }
}

extension View {
    /// Marks this view as the place of a setting, so a search can lead here.
    func settingsItem(_ item: SettingsItem?) -> some View {
        modifier(SettingsItemAnchor(item: item))
    }

    /// The padding a row in a `SettingsGroup` has.
    func settingsRowPadding() -> some View {
        padding(.horizontal, AySize.rowPadding.width).padding(.vertical, AySize.rowPadding.height)
    }
}

private struct SettingsItemAnchor: ViewModifier {
    let item: SettingsItem?
    @Environment(\.settingsTarget) private var target
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        if let item {
            content
                .background(target == item ? theme.accentPrimary.opacity(0.14) : .clear)
                .id(item)
        } else {
            content
        }
    }
}

/// A line of text in a card: a hint, a result or a refusal.
struct SettingsNote: View {
    enum Tone { case quiet, good, warning, error }

    let text: String
    var tone: Tone = .quiet

    @Environment(\.appTheme) private var theme

    init(_ text: String, tone: Tone = .quiet) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let mark { Image(systemName: mark).ayFont(10.5, .semibold).foregroundStyle(color).accessibilityHidden(true) }
            Text(text)
                .ayFont(11.5)
                .foregroundStyle(tone == .good ? theme.textSecondary : color)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private var mark: String? {
        switch tone {
        case .quiet: nil
        case .good: "checkmark"
        case .warning, .error: "exclamationmark.triangle"
        }
    }

    private var color: Color {
        switch tone {
        case .quiet: theme.textTertiary
        case .good: theme.dotHealthy
        case .warning: theme.statusWarning
        case .error: theme.errorColor
        }
    }
}

/// The name above a field.
struct SettingsFieldLabel: View {
    let text: String

    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(text).ayFont(12).foregroundStyle(theme.textSecondary)
    }
}

/// What an empty field shows. AppKit draws a field's own prompt in the color of
/// typed text, which made an example look like a value.
struct SettingsPlaceholder: View {
    let text: String
    let isShown: Bool

    @Environment(\.appTheme) private var theme

    var body: some View {
        if isShown {
            Text(text)
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A text field: 28 high in a form, 24 at the end of a row.
struct SettingsTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecret = false
    var isMono = false
    var height: CGFloat = 28
    /// What VoiceOver says, usually the name above the field
    var label: String?

    @Environment(\.appTheme) private var theme
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecret {
                SecureField("", text: $text)
            } else {
                TextField("", text: $text)
            }
        }
        .textFieldStyle(.plain)
        .modifier(FieldFont(isMono: isMono))
        .foregroundStyle(theme.textPrimary)
        .background(alignment: .leading) { SettingsPlaceholder(text: placeholder, isShown: text.isEmpty).modifier(FieldFont(isMono: isMono)) }
        .focused($isFocused)
        .padding(.horizontal, 9)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.well))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.glassBorder, lineWidth: 1))
        .ayFocusRing(radius: 6, isFocused: isFocused)
        .accessibilityLabel(label ?? placeholder)
        .accessibilityHint(text.isEmpty && label != nil ? placeholder : "")
    }

    private struct FieldFont: ViewModifier {
        let isMono: Bool
        func body(content: Content) -> some View {
            if isMono { content.ayNumber(12) } else { content.ayFont(12) }
        }
    }
}

/// A secret with a button that shows what is typed.
struct SettingsSecretField: View {
    let placeholder: String
    @Binding var text: String
    let label: String
    var onSubmit: () -> Void = {}

    @State private var isShown = false

    var body: some View {
        HStack(spacing: 6) {
            SettingsTextField(placeholder: placeholder, text: $text, isSecret: !isShown, isMono: true, label: label)
                .onSubmit(onSubmit)
            AyIconButton(icon: isShown ? "eye.slash" : "eye", label: isShown ? "Hide \(label)" : "Show \(label)") {
                isShown.toggle()
            }
        }
    }
}

/// A few choices that may not fit on one line: pills that wrap.
struct SettingsPills<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    let isSelected: (Option) -> Bool
    var isEnabled: (Option) -> Bool = { _ in true }
    let choose: (Option) -> Void

    var body: some View {
        SettingsFlow(spacing: 6) {
            ForEach(options, id: \.self) { option in
                Pill(title: label(option), isSelected: isSelected(option), isDimmed: !isEnabled(option) && !isSelected(option)) {
                    choose(option)
                }
                    .disabled(!isEnabled(option))
            }
        }
    }

    private struct Pill: View {
        let title: String
        let isSelected: Bool
        /// Only for a pill that is off by itself: a whole row that is off dims itself
        let isDimmed: Bool
        let action: () -> Void

        @Environment(\.appTheme) private var theme
        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                Text(title)
                    .ayFont(12, isSelected ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(isSelected || isHovering ? theme.raised : theme.well))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(isSelected ? theme.accentPrimary : theme.glassBorder, lineWidth: 1))
                    .contentShape(.rect)
            }
            .ayButtonStyle(radius: 6)
            .opacity(isDimmed ? 0.45 : 1)
            .onHover { isHovering = $0 }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

/// Lays views out in lines, starting a new one when the width runs out.
struct SettingsFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let frames = frames(in: width, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(in: bounds.width, subviews: subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(in width: CGFloat, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        return subviews.map { view in
            let ideal = view.sizeThatFits(.unspecified)
            let size = CGSize(width: min(ideal.width, width), height: ideal.height)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            defer {
                x += size.width + spacing
                line = max(line, size.height)
            }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}

/// Code to copy: an address, a command, a file's path.
struct SettingsCode: View {
    let text: String

    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(text)
            .ayNumber(11.5)
            .foregroundStyle(theme.textSecondary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.well)
    }
}

/// Copies text, and says so on the button until the pointer leaves it.
struct SettingsCopyButton: View {
    var title = "Copy"
    /// What VoiceOver says, such as "Copy the address"
    let label: String
    let text: () -> String

    @State private var isCopied = false

    var body: some View {
        AyButton(isCopied ? "Copied" : title, height: 24) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text(), forType: .string)
            isCopied = true
        }
        .onHover { if !$0 { isCopied = false } }
        .accessibilityLabel(isCopied ? "Copied" : label)
    }
}

/// One value out of a list too long for segments: its name on a button that
/// opens the list.
struct SettingsPicker<Option: Hashable>: View {
    let label: String
    @Binding var selection: Option
    let options: [Option]
    var height: CGFloat = 24
    let name: (Option) -> String

    @Environment(\.appTheme) private var theme

    init(label: String, selection: Binding<Option>, options: [Option], height: CGFloat = 24, name: @escaping (Option) -> String) {
        self.label = label
        self._selection = selection
        self.options = options
        self.height = height
        self.name = name
    }

    @State private var isHovering = false

    var body: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.self) { Text(name($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(name(selection)).ayFont(12).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").ayFont(9, .semibold).foregroundStyle(theme.textTertiary)
            }
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 6).fill(isHovering ? theme.hoverFill : theme.raised))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.glassBorder, lineWidth: 1))
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .ayButtonStyle(radius: 6)
        .onHover { isHovering = $0 }
        .menuIndicator(.hidden)
        .frame(maxWidth: 200)
        .fixedSize()
        .accessibilityLabel(label)
        .accessibilityValue(name(selection))
    }
}
