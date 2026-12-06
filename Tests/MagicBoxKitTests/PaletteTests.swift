import AppKit
import Testing
@testable import MagicBoxKit

@Suite struct PaletteTests {
    private func hex(_ color: NSColor, _ appearance: NSAppearance.Name) -> String {
        var out = ""
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            let c = color.usingColorSpace(.sRGB)!
            out = String(format: "%02x%02x%02x", Int((c.redComponent * 255).rounded()),
                         Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
        }
        return out
    }

    @Test func storedValueFallsBackToStandard() {
        #expect(Palette(stored: nil) == .standard && Palette(stored: "x") == .standard)
        #expect(Palette(stored: "olive") == .olive && Palette(stored: "claude") == .claude)
    }

    @Test func standardKeepsSystemColours() {
        #expect(Palette.standard.color(.key) == .systemPurple)
        #expect(Palette.standard.color(.string) == .systemRed)
        #expect(Palette.standard.color(.background) == .textBackgroundColor)
        #expect(Palette.standard.accent == nil)
    }

    @Test func themedColoursFollowLightAndDark() {
        #expect(hex(Palette.olive.color(.background), .aqua) == "f6f5ec")
        #expect(hex(Palette.olive.color(.background), .darkAqua) == "1f2118")
        #expect(hex(Palette.claude.color(.background), .aqua) == "faf9f5")
        #expect(hex(Palette.claude.accent!, .darkAqua) == "d97757")
    }
}
