import SwiftUI

/// Every button that draws itself: `.buttonStyle(.plain)` with ay-bar's
/// focus ring instead of the system's.
private struct AyPlainStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Asks the button itself for its focus: `\.isFocused` is true in every button
/// of a list that has the focus.
private struct AyPlainButton: ViewModifier {
    let radius: CGFloat
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .buttonStyle(AyPlainStyle())
            .focused($isFocused)
            .focusEffectDisabled()
            .ayFocusRing(radius: radius, isFocused: isFocused)
    }
}

/// What has the focus in a list the arrow keys move through. The list has it
/// for a button inside as well, so that button names itself and the selected
/// row leaves the ring to it.
enum AyListFocus: Hashable {
    case list
    case button(String)
}

private struct AyFocusRing: ViewModifier {
    let radius: CGFloat
    let isFocused: Bool
    @Environment(\.appTheme) private var theme
    @State private var cameByKeyboard = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if isFocused, cameByKeyboard {
                    RoundedRectangle(cornerRadius: radius + 4)
                        .strokeBorder(theme.textPrimary, lineWidth: 2)
                        .padding(-4)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: isFocused, initial: true) {
                cameByKeyboard = isFocused && NSApp.currentEvent?.type == .keyDown
            }
    }
}

/// Content that goes on past the edge of its scroll view fades out over the
/// last 24 points. It fades itself rather than under a coloured strip, so it
/// is right on every theme's background.
private struct AyEdgeFade: ViewModifier {
    let axis: Axis
    @State private var cut = Cut()

    private struct Cut: Equatable {
        var start = false
        var end = false
    }

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Cut.self) { space in
                let (offset, length, total) = axis == .vertical
                    ? (space.contentOffset.y, space.containerSize.height, space.contentSize.height)
                    : (space.contentOffset.x, space.containerSize.width, space.contentSize.width)
                // the top of a page needs no hint: the header's line ends it
                return Cut(start: axis == .horizontal && offset > 1, end: total - offset - length > 1)
            } action: { _, new in cut = new }
            .mask {
                if axis == .vertical {
                    VStack(spacing: 0) { faded }
                } else {
                    HStack(spacing: 0) { faded }
                }
            }
    }

    @ViewBuilder
    private var faded: some View {
        if cut.start { edge([.clear, .black]) }
        Color.black
        if cut.end { edge([.black, .clear]) }
    }

    private func edge(_ colors: [Color]) -> some View {
        LinearGradient(colors: colors, startPoint: axis == .vertical ? .top : .leading, endPoint: axis == .vertical ? .bottom : .trailing)
            .frame(width: axis == .horizontal ? 24 : nil, height: axis == .vertical ? 24 : nil)
    }
}

extension View {
    /// Use in place of `.buttonStyle(.plain)`. `radius` is the button's own
    /// corner; the ring sits 2 points outside it.
    func ayButtonStyle(radius: CGFloat = 6) -> some View {
        modifier(AyPlainButton(radius: radius))
    }

    /// The ring alone, for a control that is not a button, such as a text
    /// field. It shows only when the keyboard brought the focus.
    func ayFocusRing(radius: CGFloat = 6, isFocused: Bool) -> some View {
        modifier(AyFocusRing(radius: radius, isFocused: isFocused))
    }

    /// On a scroll view: the end that has more fades out, both ends when it
    /// scrolls sideways
    func ayEdgeFade(_ axis: Axis = .vertical) -> some View { modifier(AyEdgeFade(axis: axis)) }
}

extension AppThemeProvider {
    /// The one filled button of a page, a shade lighter under the pointer
    func mainButtonFill(isHovering: Bool) -> AnyShapeStyle {
        isHovering ? AnyShapeStyle(accentPrimary.mix(with: .white, by: 0.21, in: .device)) : AnyShapeStyle(accentGradient)
    }
}
