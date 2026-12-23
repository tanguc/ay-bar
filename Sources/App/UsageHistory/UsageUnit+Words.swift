import Domain

/// A unit's name on a chip and on the chart's axis — the page's words, not
/// the kernel's.
extension Days.Unit: @retroactive Identifiable {
    var label: String {
        switch self {
        case .cost: "Cost"
        case .tokens: "Tokens"
        case .cache: "Cache"
        }
    }

    /// The word under a card's total — what the number is.
    var caption: String {
        switch self {
        case .cost: "spent"
        case .tokens: "tokens"
        case .cache: "cache tokens"
        }
    }

    public var id: String { label }
}
