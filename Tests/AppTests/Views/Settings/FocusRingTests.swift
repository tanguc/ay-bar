import AppKit
import SwiftUI
import Testing
@testable import AyBar

/// The keyboard's ring in the lists of Settings, read from what is drawn.
@MainActor
@Suite(.serialized)
struct FocusRingTests {
    /// A window that counts as the key window without being on screen.
    private final class KeyWindow: NSWindow {
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
    }

    private let size = NSSize(width: 900, height: 700)
    /// Both lists end before this, so nothing beside them is compared
    private let listWidth = 200

    @Test func `should ring only the selected pane when the sidebar has the focus`() throws {
        let fixture = SettingsFixture()
        let sidebar = SettingsSidebarView(monitor: fixture.monitor, selection: .constant(.appearance))
            .modifier(SettingsFixture.Surroundings(fixture: fixture, theme: "ay"))
        let ring = try #require(try ringed(sidebar))
        #expect((30...44).contains(ring.count), "the ring is \(ring.count) points high, a pane's row 28")
    }

    @Test func `should ring only the selected provider when the list has the focus`() throws {
        let fixture = SettingsFixture()
        let pane = ProvidersPane(monitor: fixture.monitor, selection: .constant("claude"), addingAccount: false)
            .modifier(SettingsFixture.Surroundings(fixture: fixture, theme: "ay"))
        let ring = try #require(try ringed(pane))
        #expect((36...50).contains(ring.count), "the ring is \(ring.count) points high, a provider's row 34")
    }

    /// The lines, in points, that change when the keyboard gives the list the
    /// focus; `nil` when none do.
    private func ringed(_ view: some View) throws -> ClosedRange<Int>? {
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height, alignment: .topLeading))
        window.contentView = host
        defer { window.close() }

        window.makeFirstResponder(nil)
        let before = try drawn(host)
        try pressAKey()
        // the list is the first thing in the window that takes the keyboard
        window.selectKeyView(following: host)
        let after = try drawn(host)

        let changed = (0..<Int(size.height)).filter { y in
            (0..<listWidth).contains { x in before.colorAt(x: x, y: y) != after.colorAt(x: x, y: y) }
        }
        guard let first = changed.first, let last = changed.last else { return nil }
        return first...last
    }

    private func drawn(_ host: NSView) throws -> NSBitmapImageRep {
        for _ in 0..<5 {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    /// The ring shows only for a focus the keyboard brought: makes a key press
    /// the app's current event.
    private func pressAKey() throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                                  context: nil, characters: "\t", charactersIgnoringModifiers: "\t",
                                                  isARepeat: false, keyCode: 48))
        NSApplication.shared.postEvent(event, atStart: true)
        _ = NSApplication.shared.nextEvent(matching: .keyDown, until: .distantPast, inMode: .default, dequeue: true)
        try #require(NSApplication.shared.currentEvent?.type == .keyDown)
    }
}
