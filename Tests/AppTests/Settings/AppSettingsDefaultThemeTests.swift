import Testing
import Foundation
import Domain
import Infrastructure
@testable import AyBar

/// Ay is for people who never picked a theme; a picked one stays.
@Suite @MainActor
struct AppSettingsDefaultThemeTests {
    private func settings(stored json: String?) throws -> AppSettings {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("settings.json")
        if let json { try Data(json.utf8).write(to: file) }
        return AppSettings(repository: JSONSettingsRepository(store: JSONSettingsStore(fileURL: file)))
    }

    @Test func `should start on Ay`() throws {
        #expect(try settings(stored: nil).themeMode == "ay")
    }

    @Test func `should move the old default to Ay when nobody picked it`() throws {
        #expect(try settings(stored: #"{"app":{"themeMode":"system"}}"#).themeMode == "ay")
    }

    @Test func `should move a Christmas that came by itself to Ay`() throws {
        #expect(try settings(stored: #"{"app":{"themeMode":"christmas","userHasChosenTheme":false}}"#).themeMode == "ay")
    }

    @Test(arguments: ["system", "light", "dark", "cli", "christmas", "pop", "platformer"])
    func `should keep a theme the person picked`(id: String) throws {
        let kept = try settings(stored: #"{"app":{"themeMode":"\#(id)","userHasChosenTheme":true}}"#)
        #expect(kept.themeMode == id)
    }

    @Test func `should show the account a person already picked in the menu bar, else the tightest`() throws {
        #expect(try settings(stored: nil).menuBarShows == .tightest)
        #expect(try settings(stored: #"{"app":{"menuBarPercentageProviderId":"codex"}}"#).menuBarShows == .chosen)
    }

    @Test func `should draw blocks until the person picks another style`() throws {
        #expect(try settings(stored: #"{"app":{"menuBarPercentageEnabled":true}}"#).menuBarStyle == .blocks)
        #expect(try settings(stored: #"{"app":{"menuBarStyle":"numbers"}}"#).menuBarStyle == .numbers)
    }
}
