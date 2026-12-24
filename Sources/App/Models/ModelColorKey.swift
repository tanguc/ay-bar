// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain

/// Which colour each model has on the Models tab. Made once from every model
/// of the last thirty days, so a model keeps its colour from range to range.
///
/// Claude's families have fixed places in the theme's list, the newest model of
/// a family taking it; everything else follows in name order. Past the last
/// colour the list starts again, which is why the table always names the model.
struct ModelColorKey: Equatable {
    private static let places = ["opus": 0, "sonnet": 1, "haiku": 2, "fable": 3]

    /// Each model's place in the theme's list.
    private let place: [String: Int]

    init(_ models: some Sequence<String>) {
        let names = Set(models).filter { !$0.isEmpty }.sorted { $0.compare($1, options: .numeric) == .orderedAscending }
        var place: [String: Int] = [:]
        for (family, index) in Self.places {
            guard let newest = names.last(where: { $0.lowercased().hasPrefix(family) }) else { continue }
            place[newest] = index
        }
        let taken = Set(place.values)
        var next = (0...).lazy.filter { !taken.contains($0) }.makeIterator()
        for name in names where place[name] == nil { place[name] = next.next() }
        self.place = place
    }

    /// Where `model` stands in a bar: bottom first, the unnamed line on top.
    func order(_ lhs: String, _ rhs: String) -> Bool {
        (place[lhs] ?? .max, lhs) < (place[rhs] ?? .max, rhs)
    }

    func color(of model: String, in theme: any AppThemeProvider) -> Color {
        guard let index = place[model], !theme.modelColors.isEmpty else { return theme.textTertiary }
        return theme.modelColors[index % theme.modelColors.count]
    }
}
