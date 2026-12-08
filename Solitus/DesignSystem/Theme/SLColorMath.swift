import Foundation

/// A colour as red, green and blue between 0 and 1 (sRGB), without SwiftUI.
///
/// The palette's base colours are written as these (`SLPaletteLevels`), and
/// the contrast checks of DESIGN.md 9.5 are calculated with them: drawing
/// one colour over another at some opacity, and the WCAG contrast ratio
/// between two colours.
nonisolated struct SLRGB: Hashable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// From components between 0 and 255, as DESIGN.md writes them.
    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.init(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// From a 24-bit value such as `0x08090B`.
    init(hex: UInt32) {
        self.init(Int((hex >> 16) & 0xFF), Int((hex >> 8) & 0xFF), Int(hex & 0xFF))
    }

    /// From a string such as `#DCE6F5` or `DCE6F5`. Nil if the string is not
    /// six hex digits.
    init?(hexString string: String) {
        var digits = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.hasPrefix("#") {
            digits.removeFirst()
        }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else {
            return nil
        }
        self.init(hex: value)
    }

    /// `#RRGGBB`, upper case.
    var hexString: String {
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }

    static let white = SLRGB(red: 1, green: 1, blue: 1)
    static let black = SLRGB(red: 0, green: 0, blue: 0)

    /// This colour laid at `opacity` over `backdrop`: ordinary alpha
    /// blending of the sRGB values, as the screen draws a translucent layer.
    func drawn(over backdrop: SLRGB, opacity: Double) -> SLRGB {
        let alpha = min(max(opacity, 0), 1)
        return SLRGB(
            red: backdrop.red + (red - backdrop.red) * alpha,
            green: backdrop.green + (green - backdrop.green) * alpha,
            blue: backdrop.blue + (blue - backdrop.blue) * alpha
        )
    }

    /// Relative luminance as WCAG 2 defines it: 0 for black, 1 for white.
    var relativeLuminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The WCAG contrast ratio between two colours, from 1 to 21. Text
    /// needs 4.5 or more (DESIGN.md 9.5).
    func contrastRatio(with other: SLRGB) -> Double {
        let a = relativeLuminance
        let b = other.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}
