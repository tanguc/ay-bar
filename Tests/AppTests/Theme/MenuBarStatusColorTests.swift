import Domain
import SwiftUI
import Testing
@testable import AyBar

/// The menu bar shows each theme's own status colours
@MainActor
@Suite
struct MenuBarStatusColorTests {
    @Test(arguments: ["light", "dark", "cli"])
    func `should show the theme's own status colours in the menu bar`(id: String) throws {
        let theme = try #require(ThemeRegistry.shared.theme(for: id))
        for dark in [true, false] {
            #expect(theme.menuBarStatusColor(for: .healthy, darkMenuBar: dark) == theme.statusColor(for: .healthy))
        }
    }
}
