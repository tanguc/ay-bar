// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain

/// Which colour each model has on the Models tab: the theme's list by rank,
/// the largest model first. Ranked once from the whole range on show, so a
/// model keeps its colour in that range's days and hours, where another
/// model can be the largest.
///
/// *Other*, a model without a name and the ones past the theme's last colour
/// share its quiet text colour, so no two models are drawn in one bright colour.
struct ModelColorKey: Equatable {
    /// Each model's place in the theme's list.
    private let place: [String: Int]

    /// - Parameter ranked: the largest first; a name that comes twice keeps its first place
    init(_ ranked: some Sequence<String>) {
        var place: [String: Int] = [:]
        for name in ranked where !name.isEmpty && name != ModelTop.other && place[name] == nil { place[name] = place.count }
        self.place = place
    }

    func color(of model: String, in theme: any AppThemeProvider) -> Color {
        guard let index = place[model], theme.modelColors.indices.contains(index) else { return theme.textTertiary }
        return theme.modelColors[index]
    }
}
