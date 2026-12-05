import Testing
import Foundation
@testable import TosunBar

@Suite
struct URLSchemeActionTests {

    @Test(arguments: [
        ("tosun-bar://open", URLSchemeAction.open),
        ("tosun-bar://refresh", .refresh),
        ("tosun-bar://settings", .settings),
    ])
    func `should open, refresh or show settings for each documented link`(string: String, expected: URLSchemeAction) {
        let url = URL(string: string)!
        #expect(URLSchemeAction(url: url) == expected)
    }

    @Test(arguments: [
        ("tosun-bar:///open", URLSchemeAction.open),
        ("tosun-bar:///refresh", .refresh),
        ("tosun-bar:///settings", .settings),
    ])
    func `should treat the three-slash spelling of a link as the same action`(string: String, expected: URLSchemeAction) {
        let url = URL(string: string)!
        #expect(URLSchemeAction(url: url) == expected)
    }

    @Test
    func `should accept a link whatever its letter case`() {
        let url = URL(string: "TOSUN-BAR://Open")!
        #expect(URLSchemeAction(url: url) == .open)
    }

    @Test(arguments: [
        "tosun-bar://foo",
        "tosun-bar://",
        "tosun-bar:///",
        "tosun-bar://refresh/other?unexpected=1",
        "tosun-bar://open?x=1",
        "tosun-bar://open#top",
        "tosun-bar://open/",
        "tosun-bar://open/extra",
        "tosun-bar:///open/extra",
        "tosun-bar:///settings/",
        "tosun-bar:///settings?x=1",
        "tosun-bar://guest@refresh",
        "tosun-bar://refresh:443",
        "tosun-bar://user:pass@settings",
        "https://open",
    ])
    func `should ignore any link that is not exactly a documented one`(string: String) {
        let url = URL(string: string)!
        #expect(URLSchemeAction(url: url) == nil)
    }

    // MARK: - show-anyway: one click on a resting product

    @Test(arguments: [
        ("tosun-bar://show-anyway?provider=claude", "claude"),
        ("tosun-bar:///show-anyway?provider=codex", "codex"),
        // Real ids aren't all builtin-shaped: extensions are `ext-<manifest id>`,
        // custom ones come from an imported definition. The parser refuses only
        // the unsafe; the handler resolves the name against the products.
        ("tosun-bar://show-anyway?provider=ext-my-tool.v2", "ext-my-tool.v2"),
        ("tosun-bar://show-anyway?provider=ext-a-very-long-extension-identifier-1234567890",
         "ext-a-very-long-extension-identifier-1234567890"),
    ])
    func `should show the named resting provider anyway from its link`(string: String, provider: String) {
        #expect(URLSchemeAction(url: URL(string: string)!) == .showAnyway(provider: provider))
    }

    @Test(arguments: [
        "tosun-bar://show-anyway",
        "tosun-bar://show-anyway?provider=",
        "tosun-bar://show-anyway?provider=claude&x=1",
        "tosun-bar://show-anyway?provider=claude&provider=codex",
        "tosun-bar://show-anyway?provider=claude%0A",
        "tosun-bar://show-anyway?provider=claude&account=work",
        "tosun-bar://show-anyway/extra?provider=claude",
        "tosun-bar://show-anyway?provider=claude#top",
    ])
    func `should ignore a show-anyway link that isn't exactly one provider`(string: String) {
        #expect(URLSchemeAction(url: URL(string: string)!) == nil)
    }

    @Test
    func `should read back the link a resting product's notice opens`() {
        let link = URLSchemeAction.showAnywayLink(provider: "claude")

        #expect(link.absoluteString == "tosun-bar://show-anyway?provider=claude")
        #expect(URLSchemeAction(url: link) == .showAnyway(provider: "claude"))
    }

    // MARK: - use: which login new terminal sessions start with

    @Test(arguments: [
        ("tosun-bar://use?provider=claude&account=work", "claude", "work"),
        ("tosun-bar:///use?provider=codex&account=default", "codex", "default"),
        ("tosun-bar://use?account=Work%20%E2%80%94%20Acme&provider=claude", "claude", "Work — Acme"),
    ])
    func `should pick the named provider's login for new terminal sessions from a use link`(string: String, provider: String, account: String) {
        #expect(URLSchemeAction(url: URL(string: string)!) == .use(provider: provider, account: account))
    }

    @Test(arguments: [
        "tosun-bar://use",
        "tosun-bar://use?provider=claude",
        "tosun-bar://use?account=work",
        "tosun-bar://use?provider=claude&account=",
        "tosun-bar://use?provider=claude&account=work&x=1",
        "tosun-bar://use?provider=claude&provider=codex&account=work",
        "tosun-bar://use?provider=../claude&account=work",
        "tosun-bar://use/extra?provider=claude&account=work",
        "tosun-bar://use?provider=claude&account=work#top",
        "tosun-bar://guest@use?provider=claude&account=work",
    ])
    func `should ignore a use link that isn't exactly one provider and one login`(string: String) {
        #expect(URLSchemeAction(url: URL(string: string)!) == nil)
    }
}
