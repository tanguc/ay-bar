// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI

/// The popover's views. *Apps* is there once an app is, see `ClaudeMemWatch`
enum PopoverView: Hashable, CaseIterable {
    case quotas, models, apps

    var title: String {
        switch self {
        case .quotas: "Quotas"
        case .models: "Models"
        case .apps: "Apps"
        }
    }
}

/// A page that takes the place of the tabs, with a way back
enum PopoverDetail: Equatable {
    case account(String)
}

/// One tab under the header
struct PopoverTab: Identifiable, Equatable {
    let id: String
    let title: String
    let help: String
    var isSelected = false
    /// Every account of it is out and the person asked for it to rest
    var isResting = false
    static let all = "all"
}

/// All and a tab per provider. They share the width when they fit and scroll
/// when they don't.
struct PopoverTabs: View {
    let tabs: [PopoverTab]
    let select: (PopoverTab) -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(padding: 12, spreads: true)
            row(padding: 8, spreads: true)
            ScrollView(.horizontal, showsIndicators: false) {
                row(padding: 10, spreads: false).background(HorizontalScrollBooster())
            }
            .scrollPosition(id: .constant(tabs.first(where: \.isSelected)?.id), anchor: .center)
            .ayEdgeFade(.horizontal)
            .clipShape(.rect(cornerRadius: 5))
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 7).fill(theme.cardGradient))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(theme.glassBorder, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Providers")
    }

    /// Each tab as wide as its word, the room left shared between them
    private func row(padding: CGFloat, spreads: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                if spreads, tab.id != tabs.first?.id { Spacer(minLength: 0) }
                TabButton(tab: tab, padding: padding) { select(tab) }
            }
        }
        .scrollTargetLayout()
    }

    private struct TabButton: View {
        let tab: PopoverTab
        let padding: CGFloat
        let action: () -> Void
        @Environment(\.appTheme) private var theme
        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                Text(tab.title)
                    .ayFont(11.5, tab.isSelected ? .semibold : .regular)
                    .foregroundStyle(tab.isSelected ? theme.textOnSelected : isHovering ? theme.textPrimary : theme.textSecondary)
                    .opacity(tab.isResting ? 0.45 : 1)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, padding)
                    .frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 5).fill(tab.isSelected ? theme.selectedFill : .clear))
                    .contentShape(.rect)
            }
            .ayButtonStyle(radius: 5)
            .onHover { isHovering = $0 }
            .help(tab.help)
            .accessibilityAddTraits(tab.isSelected ? .isSelected : [])
        }
    }
}

/// The way back from a page, and where the page sits among its like
struct PopoverBackBar: View {
    let title: String
    var note: String? = nil
    let back: () -> Void
    @Environment(\.appTheme) private var theme
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").ayFont(9, .semibold)
                    Text(title).ayFont(11.5).lineLimit(1)
                }
                .foregroundStyle(theme.textSecondary)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(isHovering ? AnyShapeStyle(theme.raised) : AnyShapeStyle(theme.cardGradient)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(theme.glassBorder, lineWidth: 1))
                .contentShape(.rect)
            }
            .ayButtonStyle()
            .onHover { isHovering = $0 }
            .help("Back (Esc)")
            .accessibilityLabel("Back to \(title)")
            Spacer(minLength: 0)
            if let note { Text(note).ayFont(11).foregroundStyle(theme.textTertiary) }
        }
    }
}

/// An update is ready: a dot on the settings button
struct UpdateBadge: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        Circle()
            .fill(theme.accentPrimary)
            .frame(width: 9, height: 9)
            .overlay(Circle().strokeBorder(theme.well, lineWidth: 1.5))
            .accessibilityLabel("Update available")
    }
}
