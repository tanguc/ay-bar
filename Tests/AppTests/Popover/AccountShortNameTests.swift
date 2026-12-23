import Testing
@testable import AyBar

/// What accounts are called in a list
@Suite
struct AccountShortNameTests {
    @Test func `should show an email's first part and a given name whole`() {
        #expect(AccountShortName.names(["client@example.com", "Work"], isMasked: false) == ["client", "Work"])
    }

    @Test func `should add the domain only to those that would read the same`() {
        #expect(AccountShortName.names(["sam@example.com", "sam@example.org", "kim@example.com"], isMasked: false)
            == ["sam@example.com", "sam@example.org", "kim"])
    }

    @Test func `should keep a hidden email hidden`() {
        #expect(AccountShortName.names(["client@example.com"], isMasked: true) == ["c***"])
        #expect(AccountShortName.names(["sam@example.com", "sue@other.org"], isMasked: true) == ["s***@e***.com", "s***@o***.org"])
    }

    @Test func `should number hidden emails nothing else tells apart`() {
        #expect(AccountShortName.names(["sam@example.com", "sue@example.com"], isMasked: true) == ["1 s***@e***.com", "2 s***@e***.com"])
    }

    @Test func `should leave a name with an email in it alone`() {
        #expect(AccountShortName.names(["Work (sam@example.com)"], isMasked: false) == ["Work (sam@example.com)"])
    }
}
