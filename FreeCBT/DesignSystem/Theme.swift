import SwiftUI
import UIKit

/// Design tokens. One accent (evergreen), cool neutrals, one radius scale:
/// cards 20pt, fields 14pt, buttons and chips are capsules.
enum Theme {
    static let canvas = Color(light: 0xF2F4F1, dark: 0x0E1311)
    static let surface = Color(light: 0xFBFCFA, dark: 0x171E1B)
    static let ink = Color(light: 0x16201B, dark: 0xE6ECE8)
    static let inkSecondary = Color(light: 0x4F5C55, dark: 0xA3B0A9)
    static let inkTertiary = Color(light: 0x68756D, dark: 0x85928B)
    static let accent = Color(light: 0x2D6A55, dark: 0x78C2A4)
    static let accentSoft = Color(light: 0xDDEBE4, dark: 0x1D3029)
    static let onAccent = Color(light: 0xFBFCFA, dark: 0x0E1311)
    static let hairline = Color(light: 0xE0E5E1, dark: 0x25302A)
    static let alert = Color(light: 0xB3261E, dark: 0xF2B8B5)
    static let alertSoft = Color(light: 0xF9E3E1, dark: 0x3A1F1D)

    static let cardRadius: CGFloat = 20
    static let fieldRadius: CGFloat = 14
    static let gutter: CGFloat = 20
}

extension Font {
    static func rounded(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
