import Testing
@testable import AyBar

/// What Settings says about updates. The Updates page and the sidebar footer
/// print the same status, so they can never disagree.
@Suite
struct UpdateStatusTests {
    private let ready = UpdateStatus(currentVersion: "0.5.3", availableVersion: "0.5.4")
    private let upToDate = UpdateStatus(currentVersion: "0.5.3", availableVersion: nil)

    @Test func `should name the new version on the Updates page when one is ready`() {
        #expect(ready.summary == "You're on version 0.5.3. Version 0.5.4 is ready to install.")
    }

    @Test func `should say only the version you're on when no update is found`() {
        #expect(upToDate.summary == "You're on version 0.5.3.")
    }

    @Test func `should name the new version in the sidebar when one is ready`() {
        #expect(ready.footer == "0.5.3, 0.5.4 available")
    }

    @Test func `should say up to date in the sidebar when no update is found`() {
        #expect(upToDate.footer == "0.5.3, up to date")
    }

    @Test func `should offer to install the update when one is ready`() {
        #expect(ready.buttonTitle == "Install update")
    }

    @Test func `should offer to check for updates when no update is found`() {
        #expect(upToDate.buttonTitle == "Check now")
    }

    @Test func `should say only the version when the build can't look for updates`() {
        #expect(UpdateStatus(currentVersion: "0.5.3", availableVersion: nil, canCheck: false).footer == "0.5.3")
    }
}
