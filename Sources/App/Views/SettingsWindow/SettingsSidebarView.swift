import SwiftUI
import Domain

/// The panes, in groups, with the version at the bottom. The arrow keys move
/// through it once it has the focus.
struct SettingsSidebarView: View {
    let monitor: QuotaMonitor
    /// `nil` while a search shows its results
    @Binding var selection: SettingsSection?
    /// The panes a search found something in; `nil` for all of them
    var visible: Set<SettingsSection>?

    @Environment(\.appTheme) private var theme
    @FocusState private var focus: AyListFocus?
    #if ENABLE_SPARKLE
    @Environment(\.sparkleUpdater) private var sparkleUpdater
    #endif

    private var updateStatus: UpdateStatus {
        #if ENABLE_SPARKLE
        UpdateStatus(updater: sparkleUpdater)
        #else
        .installed
        #endif
    }

    private var enabledProviders: Int { monitor.productTabs.filter(\.isEnabled).count }

    private var listed: [SettingsSection] {
        SettingsSectionGroup.allCases.flatMap(\.sections).filter(isVisible)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // the traffic lights
            Color.clear.frame(height: 28)

            HStack(spacing: 8) {
                Image("AppLogo")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
                Text("ay-bar")
                    .ayFont(13, .semibold)
                    .foregroundStyle(theme.textPrimary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 14)
            .padding(.bottom, -8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(SettingsSectionGroup.allCases) { group in
                        let sections = group.sections.filter(isVisible)
                        if !sections.isEmpty {
                            Text(group.title)
                                .ayFont(10.5, .semibold)
                                .foregroundStyle(theme.textTertiary)
                                .padding(EdgeInsets(top: 12, leading: 10, bottom: 4, trailing: 10))
                                .accessibilityAddTraits(.isHeader)
                            ForEach(sections) { section in
                                Item(section: section, isSelected: selection == section, isListFocused: focus == .list,
                                     count: section == .providers ? enabledProviders : nil) {
                                    selection = section
                                }
                                .focused($focus, equals: .button(section.rawValue))
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .ayEdgeFade()
            .padding(.horizontal, -4)
            .focusable()
            .focused($focus, equals: .list)
            .focusEffectDisabled()
            .onMoveCommand(perform: move)

            footer
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
        .frame(width: AySize.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.sidebarBackground)
        .overlay(alignment: .trailing) { Rectangle().fill(theme.glassBorder).frame(width: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings panes")
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if updateStatus.canCheck {
                AyDot(color: updateStatus.availableVersion == nil ? theme.dotHealthy : theme.accentPrimary, size: 6)
            }
            (Text(updateStatus.currentVersion).monospaced() + Text(updateStatus.footerNote))
                .ayFont(11)
                .foregroundStyle(theme.textTertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(updateStatus.footer)
    }

    private func isVisible(_ section: SettingsSection) -> Bool { visible?.contains(section) ?? true }

    private func move(_ direction: MoveCommandDirection) {
        let step = switch direction {
        case .up: -1
        case .down: 1
        default: 0
        }
        guard step != 0, !listed.isEmpty else { return }
        guard let current = selection.flatMap(listed.firstIndex(of:)) else { return selection = listed.first }
        selection = listed[min(max(current + step, 0), listed.count - 1)]
    }

    private struct Item: View {
        let section: SettingsSection
        let isSelected: Bool
        /// The list takes the arrow keys; its selected row wears the ring
        let isListFocused: Bool
        var count: Int?
        let action: () -> Void

        @Environment(\.appTheme) private var theme
        @State private var isHovering = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: 9) {
                    Image(systemName: section.symbolName)
                        .ayFont(12.5)
                        .foregroundStyle(isSelected ? theme.accentPrimary : theme.textTertiary)
                        .frame(width: 15)
                        .accessibilityHidden(true)
                    Text(section.title)
                        .ayFont(13, isSelected ? .semibold : .regular)
                        .foregroundStyle(isSelected ? theme.textPrimary : theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let count {
                        Text("\(count)")
                            .ayNumber(10.5)
                            .foregroundStyle(theme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 8).fill(theme.raised))
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? theme.accentPrimary.opacity(0.18) : (isHovering ? theme.raised : .clear)))
                .contentShape(.rect)
            }
            .ayButtonStyle(radius: 6)
            .ayFocusRing(radius: 6, isFocused: isSelected && isListFocused)
            .onHover { isHovering = $0 }
            .accessibilityLabel(count.map { "\(section.title), \($0) on" } ?? section.title)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}
