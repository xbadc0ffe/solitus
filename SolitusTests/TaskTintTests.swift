import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import Solitus

/// Task colours: which colour tints a card, the presets, and the theme seam
/// that carries a colour to the card (DESIGN.md 4.3 and 7.2).
struct TaskTintTests {
    private let blue = "#5E9EFF"
    private let green = "#5CCF7E"

    // MARK: Precedence

    @Test func theTasksOwnColourWins() {
        #expect(TaskTint.resolvedHex(task: blue, category: green) == blue)
    }

    @Test func withoutItsOwnColourATaskTakesItsCategorys() {
        #expect(TaskTint.resolvedHex(task: nil, category: green) == green)
    }

    @Test func withNeitherTheCardKeepsTheGlassTint() {
        #expect(TaskTint.resolvedHex(task: nil, category: nil) == nil)
    }

    @Test func anUnreadableColourCountsAsNone() {
        #expect(TaskTint.resolvedHex(task: "blue", category: green) == green)
        #expect(TaskTint.resolvedHex(task: "", category: "#12345") == nil)
    }

    @Test func coloursAreNormalised() {
        #expect(TaskTint.normalised("5e9eff") == blue)
        #expect(TaskTint.normalised(" #5e9eff ") == blue)
        #expect(TaskTint.normalised(nil) == nil)
        #expect(TaskTint.normalised("#XYZXYZ") == nil)
    }

    @Test func coloursAreNamed() {
        #expect(TaskTint.name(of: blue) == "Blue")
        #expect(TaskTint.name(of: "#5e9eff") == "Blue")
        #expect(TaskTint.name(of: nil) == "None")
        #expect(TaskTint.name(of: "nonsense") == "None")
        #expect(TaskTint.name(of: "#123456") == "Custom")
    }

    @Test func aTaskResolvesItsOwnTint() throws {
        let fixture = try StoreFixture()
        let task = try fixture.makeTask(name: "Walk")
        #expect(task.tintHex == nil)
        let category = TaskCategory(name: "Health", colorHex: green, createdAt: Date(timeIntervalSince1970: 0))
        fixture.context.insert(category)
        task.category = category
        #expect(task.tintHex == green)
        task.colorHex = blue
        #expect(task.tintHex == blue)
    }

    // MARK: Presets

    @Test func presetsAreDistinctReadableColours() {
        let presets = SLTintPreset.taskColors
        #expect(presets.count == 8)
        #expect(Set(presets.map(\.name)).count == presets.count)
        #expect(Set(presets.map(\.rgb)).count == presets.count)
        for preset in presets {
            #expect(SLRGB(hexString: preset.hex)?.hexString == preset.hex, "\(preset.name)")
            #expect(SLTintPreset.taskColor(hex: preset.hex.lowercased()) == preset)
        }
        // None of them is a glass tint, so a task colour always shows.
        for glass in SLTintPreset.glassTints {
            #expect(SLTintPreset.taskColor(hex: glass.hex) == nil)
        }
    }

    /// Red means a logged Avoid task and orange means heat (DESIGN.md 9), so
    /// no saturated preset has a hue within 12 degrees of either.
    @Test func noPresetReadsAsAlertRedOrHeatOrange() {
        func hueAndSaturation(_ c: SLRGB) -> (hue: Double, saturation: Double) {
            let high = max(c.red, c.green, c.blue)
            let low = min(c.red, c.green, c.blue)
            let range = high - low
            guard range > 0 else { return (0, 0) }
            var hue: Double
            if high == c.red {
                hue = (c.green - c.blue) / range
            } else if high == c.green {
                hue = 2 + (c.blue - c.red) / range
            } else {
                hue = 4 + (c.red - c.green) / range
            }
            hue *= 60
            if hue < 0 { hue += 360 }
            return (hue, range / high)
        }
        func distance(_ a: Double, _ b: Double) -> Double {
            let d = abs(a - b).truncatingRemainder(dividingBy: 360)
            return min(d, 360 - d)
        }
        let alert = hueAndSaturation(SLPaletteLevels.alert).hue
        // The two brightest heat steps (DESIGN.md 9.3), which read as orange.
        let heat = [
            hueAndSaturation(SLRGB(232, 120, 16)).hue,
            hueAndSaturation(SLRGB(255, 164, 44)).hue,
        ]
        for preset in SLTintPreset.taskColors {
            let (hue, saturation) = hueAndSaturation(preset.rgb)
            guard saturation >= 0.5 else { continue }
            #expect(distance(hue, alert) >= 12, "\(preset.name) is too close to the alert red")
            for heatHue in heat {
                #expect(distance(hue, heatHue) >= 12, "\(preset.name) is too close to heat orange")
            }
        }
    }

    /// On a card a colour shows at 3% to 24% over the dark ground. Full
    /// fills of any two presets, or of a preset and the default glass tint,
    /// differ by a CIE76 distance of 10 or more.
    @Test func presetsCanBeToldApartOnACard() {
        func lab(_ c: SLRGB) -> (Double, Double, Double) {
            func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            let r = linear(c.red), g = linear(c.green), b = linear(c.blue)
            let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
            func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
            return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
        }
        func fill(_ tint: SLRGB) -> SLRGB {
            let surface = tint.drawn(over: SLPaletteLevels.ground, opacity: SLPaletteLevels.surfaceTop)
            return tint.drawn(over: surface, opacity: SLPaletteLevels.fillTop)
        }
        let colors = SLTintPreset.taskColors + [SLTintPreset.glassTints[0]]
        for (i, a) in colors.enumerated() {
            for b in colors[(i + 1)...] {
                let la = lab(fill(a.rgb)), lb = lab(fill(b.rgb))
                let distance = sqrt(pow(la.0 - lb.0, 2) + pow(la.1 - lb.1, 2) + pow(la.2 - lb.2, 2))
                #expect(distance >= 10, "\(a.name) and \(b.name): \(distance)")
            }
        }
    }

    // MARK: The theme seam

    @Test func tintingChangesOnlyWhatIsMadeFromTheTint() {
        let theme = SLTheme.dark
        let tinted = theme.tinted(hex: blue)
        let palette = tinted.palette
        let base = theme.palette
        #expect(palette.tint == Color(SLRGB(hex: 0x5E9EFF)))
        #expect(palette.surfaceTop != base.surfaceTop)
        #expect(palette.fillTop != base.fillTop)
        #expect(palette.surfaceBorderTint != base.surfaceBorderTint)
        #expect(palette.iconGhost != base.iconGhost)
        // Meaning-bearing colours and text stay.
        #expect(palette.alertFillTop == base.alertFillTop)
        #expect(palette.alertEdge == base.alertEdge)
        #expect(palette.heatRamp == base.heatRamp)
        #expect(palette.textPrimary == base.textPrimary)
        #expect(palette.cardTextSecondary == base.cardTextSecondary)
        #expect(palette.ground == base.ground)
        #expect(tinted.metrics == theme.metrics)
    }

    @Test func noColourKeepsTheTheme() {
        #expect(SLTheme.dark.tinted(hex: nil) == SLTheme.dark)
        #expect(SLTheme.dark.tinted(hex: "not a colour") == SLTheme.dark)
    }

    @Test func tintingKeepsIncreasedContrast() {
        let theme = SLTheme.darkTinted(hex: SLPalette.defaultTintHex, increasedContrast: true)
        let tinted = theme.tinted(hex: green)
        #expect(tinted.palette.increasedContrast)
        #expect(tinted.palette.textSecondary == Color.white)
        #expect(tinted.palette.surfaceBorder == theme.palette.surfaceBorder)
    }
}
