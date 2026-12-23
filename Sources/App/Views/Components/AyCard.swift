import SwiftUI

extension View {
    /// The theme's card behind this view: fill, border and, for printed
    /// themes, the shadow. Add the padding yourself.
    /// - Parameters:
    ///   - radius: 8 in the popover, 10 in Settings
    ///   - border: a colour for a card that needs attention. A printed theme
    ///     keeps its ink outline.
    ///   - isRaised: one step lighter, for a hovered card
    func ayCard(radius: CGFloat = AySize.cardRadius, border: Color? = nil, isRaised: Bool = false) -> some View {
        modifier(AyCard(radius: radius, border: border, isRaised: isRaised))
    }
}

private struct AyCard: ViewModifier {
    let radius: CGFloat
    let border: Color?
    let isRaised: Bool
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content
            .background {
                shape.fill(theme.cardGradient)
                    .overlay(shape.fill(isRaised ? theme.raised : .clear))
                    .themeShadow(theme)
            }
            .overlay(shape.strokeBorder(theme.isOutlined ? theme.glassBorder : border ?? theme.glassBorder, lineWidth: theme.cardBorderWidth))
    }
}

/// A line between two rows or sections
struct AyDivider: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        Rectangle().fill(theme.glassBorder).frame(height: 1).accessibilityHidden(true)
    }
}

/// A section's title with a quiet note at its right edge
struct AySectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .ayFont(11, .semibold)
                .foregroundStyle(theme.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
                .ayFont(11)
                .foregroundStyle(theme.textTertiary)
        }
    }
}

extension AySectionHeader where Trailing == Text {
    init(_ title: String, note: String = "") {
        self.init(title: title) { Text(note) }
    }
}

/// A popover section: the line above it, its header and its content
struct AySection<Content: View>: View {
    let title: String
    var note: String = ""
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AySectionHeader(title, note: note)
            content
        }
        .padding(.horizontal, AySize.sectionPadding.width)
        .padding(.vertical, AySize.sectionPadding.height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { AyDivider() }
    }
}
