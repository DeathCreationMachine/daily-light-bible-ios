import SwiftUI

// Warm cream + deep blue editorial theme, ported from the RN design tokens.
// No gradients, glow, or glass — flat surfaces, hairline rules, serif scripture.
enum Theme {
    static let bg = Color.dynamic(light: 0xFAF5EB, dark: 0x0C1826)
    static let surface = Color.dynamic(light: 0xFFFDF7, dark: 0x132539)
    static let surfaceAlt = Color.dynamic(light: 0xF1E8D8, dark: 0x1B3049)
    static let ink = Color.dynamic(light: 0x1C2A3A, dark: 0xF3ECDD)
    static let muted = Color.dynamic(light: 0x6B7280, dark: 0xA8B3C0)
    static let line = Color.dynamic(light: 0xE3D9C6, dark: 0x2A415C)
    static let navy = Color.dynamic(light: 0x12263F, dark: 0xFAF5EB)
    static let navyInk = Color.dynamic(light: 0xFAF5EB, dark: 0x12263F)
    static let gold = Color.dynamic(light: 0xB98A2F, dark: 0xD9B36A)
    static let goldSoft = Color.dynamic(light: 0xF3E5C3, dark: 0x3A3220)
    static let danger = Color.dynamic(light: 0xB42318, dark: 0xF08A80)
    static let success = Color.dynamic(light: 0x2E7D52, dark: 0x7FC8A4)
    static let deepBlue = Color(hex: 0x12263F)
    static let cream = Color(hex: 0xFAF5EB)
}

extension Color {
    init(hex: UInt) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
    static func dynamic(light: UInt, dark: UInt) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light))
        })
    }
}

struct HighlightColor: Identifiable {
    let id: String
    let label: String
    let color: Color
}

enum Highlights {
    static let all: [HighlightColor] = [
        HighlightColor(id: "gold", label: "Gold", color: .dynamic(light: 0xF7E3A1, dark: 0x5C4A14)),
        HighlightColor(id: "rose", label: "Rose", color: .dynamic(light: 0xF6CFCF, dark: 0x5C2626)),
        HighlightColor(id: "sage", label: "Sage", color: .dynamic(light: 0xCFE3C8, dark: 0x2E4A28)),
        HighlightColor(id: "sky", label: "Sky", color: .dynamic(light: 0xC9DDF2, dark: 0x24425F)),
        HighlightColor(id: "lilac", label: "Lilac", color: .dynamic(light: 0xDDD2F0, dark: 0x40335C)),
    ]
    static func color(for id: String) -> Color {
        all.first { $0.id == id }?.color ?? .clear
    }
}

extension Font {
    static func scripture(_ size: Double) -> Font { .system(size: size, design: .serif) }
    static func display(_ size: Double, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}
