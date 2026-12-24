// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain

/// One line of the search results: a setting, or a provider by its name.
enum SettingsSearchResult: Hashable, Identifiable {
    case setting(SettingsItem)
    case provider(id: String, name: String)

    var id: String {
        switch self {
        case .setting(let item): "setting.\(item.rawValue)"
        case .provider(let id, _): "provider.\(id)"
        }
    }

    var section: SettingsSection {
        switch self {
        case .setting(let item): item.section
        case .provider: .providers
        }
    }

    var title: String {
        switch self {
        case .setting(let item): item.title
        case .provider(_, let name): name
        }
    }

    /// Providers named like the search come first, then the settings.
    static func matching(_ filter: String, providers: [(id: String, name: String)],
                         isShown: (SettingsItem) -> Bool = { _ in true }) -> [SettingsSearchResult] {
        let query = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return [] }
        let named = providers.filter { $0.name.lowercased().contains(query) || $0.id.contains(query) }
        return named.map { .provider(id: $0.id, name: $0.name) } + SettingsItem.matching(filter).filter(isShown).map { .setting($0) }
    }
}

/// What the search found, in place of a pane. Return opens the marked line,
/// the arrow keys move the mark, a click opens any line.
struct SettingsSearchResults: View {
    let query: String
    let results: [SettingsSearchResult]
    let marked: SettingsSearchResult?
    let open: (SettingsSearchResult) -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 20) {
                    SettingsPaneHeader(title: "Search", subtitle: subtitle) { EmptyView() }
                    if !results.isEmpty {
                        SettingsGroup {
                            ForEach(results) { result in
                                Row(result: result, isMarked: result == marked) { open(result) }
                                    .id(result)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .ayEdgeFade()
            .onChange(of: marked) { _, marked in
                if let marked { proxy.scrollTo(marked) }
            }
        }
    }

    private var subtitle: String {
        switch results.count {
        case 0: "No setting matches \"\(query)\"."
        case 1: "1 setting matches \"\(query)\"."
        default: "\(results.count) settings match \"\(query)\"."
        }
    }

    private struct Row: View {
        let result: SettingsSearchResult
        let isMarked: Bool
        let action: () -> Void

        @Environment(\.appTheme) private var theme
        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: 10) {
                    Image(systemName: result.section.symbolName)
                        .ayFont(12)
                        .foregroundStyle(isMarked ? theme.accentPrimary : theme.textTertiary)
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    Text(result.title)
                        .ayFont(13, .medium)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 12)
                    Text(result.section.title)
                        .ayFont(11.5)
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.horizontal, AySize.rowPadding.width)
                .frame(height: 34)
                .background(isMarked ? theme.accentPrimary.opacity(0.18) : (isHovering ? theme.raised : .clear))
                .contentShape(.rect)
            }
            .ayButtonStyle(radius: 6)
            .onHover { isHovering = $0 }
            .accessibilityLabel("\(result.title), \(result.section.title)")
            .accessibilityAddTraits(isMarked ? .isSelected : [])
        }
    }
}

/// The search field at the window's top right corner.
struct SettingsSearchField: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    let move: (Int) -> Void
    let submit: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .ayFont(11, .medium)
                .foregroundStyle(theme.textTertiary)
                .accessibilityHidden(true)
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .ayFont(12)
                .foregroundStyle(theme.textPrimary)
                .background(alignment: .leading) { SettingsPlaceholder(text: "Search settings", isShown: text.isEmpty).ayFont(12) }
                .focused($isFocused)
                .accessibilityLabel("Search settings")
                .onSubmit(submit)
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onExitCommand {
                    if text.isEmpty { isFocused = false } else { text = "" }
                }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").ayFont(11).foregroundStyle(theme.textTertiary)
                }
                .ayButtonStyle(radius: 6)
                .help("Clear the search")
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 9)
        .frame(width: 220, height: 26)
        .background(RoundedRectangle(cornerRadius: 7).fill(theme.cardGradient))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.glassBorder, lineWidth: 1))
        .ayFocusRing(radius: 7, isFocused: isFocused)
    }
}
