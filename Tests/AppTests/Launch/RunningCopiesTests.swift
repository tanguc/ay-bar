// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Testing
@testable import AyBar

@Suite
struct RunningCopiesTests {
    private typealias Copy = RunningCopies.Copy
    private let new = Copy(pid: 10, bundle: URL(fileURLWithPath: "/Applications/ay-bar.app"))
    private let old = Copy(pid: 20, bundle: URL(fileURLWithPath: "/Applications/AyBar.app"))

    @Test func `quits a running AyBar when ay-bar starts`() {
        #expect(RunningCopies.toQuitAtLaunch([old, new], own: new.pid) == [old])
    }

    @Test func `quits an older ay-bar when a second one starts`() {
        let second = Copy(pid: 30, bundle: URL(fileURLWithPath: "/Users/me/Applications/ay-bar.app"))
        #expect(RunningCopies.toQuitAtLaunch([new, second], own: second.pid) == [new])
    }

    @Test func `quits nothing when it runs alone`() {
        #expect(RunningCopies.toQuitAtLaunch([new], own: new.pid).isEmpty)
        #expect(RunningCopies.toQuitWhileRunning([new], own: new).isEmpty)
    }

    @Test func `quits an AyBar that starts later, from its login item for instance`() {
        #expect(RunningCopies.toQuitWhileRunning([new, old], own: new) == [old])
    }

    @Test func `leaves a newer ay-bar alone, since that one quits this one`() {
        let second = Copy(pid: 30, bundle: URL(fileURLWithPath: "/Users/me/Applications/ay-bar.app"))
        #expect(RunningCopies.toQuitWhileRunning([new, second], own: new).isEmpty)
    }

    @Test func `the built app has the new name and keeps its bundle id`() {
        #expect(Bundle.main.bundleURL.lastPathComponent == "ay-bar.app")
        #expect(Bundle.main.executableURL?.lastPathComponent == "ay-bar")
        #expect(Bundle.main.infoDictionary?["CFBundleName"] as? String == "ay-bar")
        #expect(Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String == "ay-bar")
        // tests are hosted by the Debug build
        #expect(Bundle.main.bundleIdentifier == "com.tanguc.aybar.debug")
    }
}
