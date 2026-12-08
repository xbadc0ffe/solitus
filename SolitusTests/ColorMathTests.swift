import Foundation
import Testing
@testable import Solitus

/// The colour maths behind the contrast checks (DESIGN.md 9.5).
struct ColorMathTests {
    @Test func readsAndWritesHexStrings() {
        #expect(SLRGB(hexString: "#DCE6F5") == SLRGB(220, 230, 245))
        #expect(SLRGB(hexString: "dce6f5") == SLRGB(220, 230, 245))
        #expect(SLRGB(hexString: " #08090B ") == SLRGB(hex: 0x08090B))
        #expect(SLRGB(hex: 0xDCE6F5).hexString == "#DCE6F5")
        #expect(SLRGB(220, 230, 245).hexString == "#DCE6F5")
    }

    @Test func refusesAnythingButSixHexDigits() {
        #expect(SLRGB(hexString: "") == nil)
        #expect(SLRGB(hexString: "#DCE6F") == nil)
        #expect(SLRGB(hexString: "#DCE6F5A") == nil)
        #expect(SLRGB(hexString: "#GGGGGG") == nil)
        #expect(SLRGB(hexString: "+12345") == nil)
        #expect(SLRGB(hexString: "##DCE6F5") == nil)
    }

    @Test func luminanceFollowsWCAG() {
        #expect(isClose(SLRGB.white.relativeLuminance, 1))
        #expect(isClose(SLRGB.black.relativeLuminance, 0))
        // Mid grey #777777 is about 0.184.
        #expect(isClose(SLRGB(hex: 0x777777).relativeLuminance, 0.18447, tolerance: 1e-4))
    }

    @Test func contrastRunsFromOneToTwentyOne() {
        #expect(isClose(SLRGB.white.contrastRatio(with: .black), 21))
        #expect(isClose(SLRGB.black.contrastRatio(with: .white), 21))
        #expect(isClose(SLRGB(hex: 0x336699).contrastRatio(with: SLRGB(hex: 0x336699)), 1))
        // #767676 on white is the well-known 4.54:1.
        #expect(isClose(SLRGB(hex: 0x767676).contrastRatio(with: .white), 4.54, tolerance: 0.01))
    }

    @Test func drawingBlendsByOpacity() {
        let ground = SLPaletteLevels.ground
        #expect(SLRGB.white.drawn(over: ground, opacity: 0) == ground)
        #expect(SLRGB.white.drawn(over: ground, opacity: 1) == .white)
        let half = SLRGB.white.drawn(over: .black, opacity: 0.5)
        #expect(isClose(half.red, 0.5) && isClose(half.green, 0.5) && isClose(half.blue, 0.5))
        // Out-of-range opacities clamp.
        #expect(SLRGB.white.drawn(over: ground, opacity: 2) == .white)
    }

    @Test func theGlassTintsStartWithTheDefault() {
        #expect(SLTintPreset.glassTints.first?.hex == SLPalette.defaultTintHex)
        #expect(SLTintPreset.glassTints.first?.rgb == SLPaletteLevels.defaultTint)
        #expect(Set(SLTintPreset.glassTints.map(\.hex)).count == SLTintPreset.glassTints.count)
        for tint in SLTintPreset.glassTints {
            #expect(SLRGB(hexString: tint.hex)?.hexString == tint.hex, "\(tint.name)")
        }
    }
}
