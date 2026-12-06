import Foundation
import Testing
@testable import MagicBoxKit

@Suite struct AppearanceTests {
    @Test func transparencyIsClampedAndStepped() {
        #expect(Appearance.clamp(-1) == 0)
        #expect(Appearance.clamp(2) == 1)
        #expect(Appearance.stepped(0, by: 1) == 0.1)
        #expect(Appearance.stepped(0.9, by: 1) == 1)
        #expect(Appearance.stepped(1, by: 1) == 1)
        #expect(Appearance.stepped(0.05, by: -1) == 0)
    }

    @Test func reduceTransparencyForcesOpaque() {
        #expect(Appearance.backgroundOpacity(transparency: 0.6, reduceTransparency: false) == 0.4)
        #expect(Appearance.backgroundOpacity(transparency: 0.6, reduceTransparency: true) == 1)
    }
}
