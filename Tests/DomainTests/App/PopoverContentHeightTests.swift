import Testing
import Foundation
@testable import Domain

@Suite
struct PopoverContentHeightTests {
    @Test(arguments: [560.0, 735.0, 800.0, 982.0, 1200.0])
    func `should never make the popover taller than the screen`(screenHeight: Double) {
        let cap = PopoverContentHeight.maxHeight(visibleScreenHeight: screenHeight)
        #expect(cap + PopoverContentHeight.chrome <= screenHeight)
    }

    @Test
    func `should stop at its ceiling on a tall display and scroll the rest`() {
        #expect(PopoverContentHeight.maxHeight(visibleScreenHeight: 1600) == PopoverContentHeight.ceiling)
    }

    @Test
    func `should leave more room for the header and footer at a larger text size`() {
        let normal = PopoverContentHeight.maxHeight(visibleScreenHeight: 800)
        let large = PopoverContentHeight.maxHeight(visibleScreenHeight: 800, scale: 1.2)
        #expect(large < normal)
    }

    @Test
    func `should keep a usable height rather than collapse on a tiny display`() {
        #expect(PopoverContentHeight.maxHeight(visibleScreenHeight: 300) == PopoverContentHeight.usableFloor)
    }
}
