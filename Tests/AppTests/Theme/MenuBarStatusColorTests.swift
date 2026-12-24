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

    @Test func `should show Ay's low numbers in the popover's amber and keep orange for almost empty`() {
        let ay = BlockTheme.ay
        #expect(ay.menuBarStatusColor(for: .warning, darkMenuBar: true) == Color(hex: 0xF3BB62))
        #expect(ay.menuBarStatusColor(for: .warning, darkMenuBar: true) == ay.statusColor(for: .warning))
        for status in [QuotaStatus.critical, .depleted] {
            #expect(ay.menuBarStatusColor(for: status, darkMenuBar: true) == BlockTheme.orange)
            #expect(ay.menuBarStatusColor(for: status, darkMenuBar: false) == BlockTheme.orangeOnLight)
        }
        #expect(ay.menuBarStatusColor(for: .warning, darkMenuBar: false) == BlockTheme.amberOnLight)
    }

    @Test(arguments: [(26.0, 0xF7EFEB), (25, 0xF7EFEB), (24.9, 0xF3BB62), (10, 0xF3BB62), (9.9, 0xFF6A45), (0, 0xFF6A45)])
    func `should turn amber and then orange at the levels of Notify, the defaults here`(left: Double, hex: UInt32) {
        let status = StatusPolicy.absolute.levels.status(percentLeft: left)
        let shown = status == .healthy ? BlockTheme.ay.statusColor(for: status) : BlockTheme.ay.menuBarStatusColor(for: status, darkMenuBar: true)
        #expect(shown == Color(hex: hex))
    }

    @Test func `should follow levels the person changed`() {
        let levels = StatusLevels(warning: 40, critical: 30)
        #expect(BlockTheme.ay.menuBarStatusColor(for: levels.status(percentLeft: 35), darkMenuBar: true) == BlockTheme.amber)
        #expect(BlockTheme.ay.menuBarStatusColor(for: levels.status(percentLeft: 24), darkMenuBar: true) == BlockTheme.orange)
    }

    @Test(arguments: BlockTheme.all)
    func `should keep the blocks orange when low, and the other themes' numbers as they were`(theme: BlockTheme) {
        #expect(theme.menuBarBlockColor(for: .warning, darkMenuBar: true) == BlockTheme.orange)
        #expect(theme.id == "ay" || theme.menuBarStatusColor(for: .warning, darkMenuBar: true) == BlockTheme.orange)
    }

    @Test func `should draw every pace mark in Ay's quiet text colour`() {
        #expect(BlockTheme.ay.paceMark == Color(hex: 0xA99A92))
        #expect(BlockTheme.all.filter { $0.id != "ay" }.allSatisfy { $0.paceMark == nil })
    }

    @Test func `should keep the menu bar's and the mark's colours under a status colour the person chose`() {
        var overrides = StatusColorOverrides.none
        overrides[.healthy] = RGBColorValue(red: 0, green: 1, blue: 0)
        let theme = StatusColorOverridingTheme(base: BlockTheme.ay, policy: StatusColorPolicy(overrides: overrides, highContrastEnabled: false),
                                               palette: .dark)
        #expect(theme.menuBarStatusColor(for: .warning, darkMenuBar: true) == BlockTheme.amber)
        #expect(theme.menuBarBlockColor(for: .warning, darkMenuBar: true) == BlockTheme.orange)
        #expect(theme.paceMark == BlockTheme.ay.paceMark)
    }
}
