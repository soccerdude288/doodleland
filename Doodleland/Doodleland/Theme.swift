import SwiftUI
import UIKit

// MARK: - Hex color helpers

extension Color {
    init(hex: String) {
        let ui = UIColor(hex: hex)
        self.init(ui)
    }
}

extension UIColor {
    convenience init(hex raw: String) {
        var h = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        let r = CGFloat((v & 0xFF0000) >> 16) / 255
        let g = CGFloat((v & 0x00FF00) >> 8) / 255
        let b = CGFloat(v & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}

// MARK: - Design tokens (Pastel Pop — the shipping default)

enum Theme {
    static let bg1    = Color(hex: "fff6ef")
    static let bg2    = Color(hex: "ffe9dc")
    static let panel  = Color.white
    static let accent = Color(hex: "ff8e72")
    /// Deeper coral used BEHIND white text on filled CTA buttons. White-on-this is 4.59:1
    /// (WCAG AA ≥ 4.5:1); the soft `accent` (2.24:1) is kept for tints/rings/non-text fills.
    static let accentStrong = Color(hex: "cc4a2a")
    static let accent2 = Color(hex: "7cc7c0")
    static let ink    = Color(hex: "3a3330")
    static let inkMuted = Color(hex: "8b8178")
    static let mascot = Color(hex: "ffb27a")
    static let chip   = Color(hex: "fff0e6")
    static let stageInset = Color(hex: "faf7f3")
    static let radius: CGFloat = 30

    static let inkHex = "2b2b2b"

    /// The 12 coloring swatches.
    static let palette: [String] = [
        "ff5a5a", "ff8a3d", "ffd23e", "7ed957", "3fc4b0", "4aa8ff",
        "5a6cff", "a86bff", "ff6fc1", "8b5a2b", "2b2b2b", "ffffff"
    ]

    /// Soft tints used for colorful gallery thumbnails (preview only).
    static let tints: [String] = [
        "ffd5d5", "ffe6b3", "cdeecb", "bfe3ff", "e2d2ff", "ffcce9", "d7f0e3", "ffe0c2"
    ]

    /// Sticker reward pool.
    static let stickers = ["🌟", "🌈", "🎉", "💖", "🍭", "🦄", "🎀", "⭐", "🌻", "🦋", "🎈", "🍪"]

    /// Human-readable names for the 12 swatches (VoiceOver).
    static func colorName(_ hex: String) -> String {
        switch hex {
        case "ff5a5a": return "Red"
        case "ff8a3d": return "Orange"
        case "ffd23e": return "Yellow"
        case "7ed957": return "Green"
        case "3fc4b0": return "Teal"
        case "4aa8ff": return "Blue"
        case "5a6cff": return "Royal blue"
        case "a86bff": return "Purple"
        case "ff6fc1": return "Pink"
        case "8b5a2b": return "Brown"
        case "2b2b2b": return "Black"
        case "ffffff": return "White"
        default: return "Color"
        }
    }
}

extension UIColor {
    /// Lowercase 6-digit hex (no #). Round-trips with `UIColor(hex:)` for persistence.
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func clamp(_ v: CGFloat) -> Int { Int((max(0, min(1, v)) * 255).rounded()) }
        return String(format: "%02x%02x%02x", clamp(r), clamp(g), clamp(b))
    }

    /// True for the white swatch (so filling with white doesn't count as "colored").
    var isApproxWhite: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return r >= 0.97 && g >= 0.97 && b >= 0.97
    }
}

enum Mode: String { case little, big }
