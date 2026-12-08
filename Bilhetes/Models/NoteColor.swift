import AppKit

/// Sticky-note palette. Each color has a light and a dark variant.
nonisolated enum NoteColor: String, Codable, CaseIterable, Sendable {
    case yellow, orange, pink, purple, blue, green, gray

    /// Background of the card: a clean pastel in light mode; in dark mode a dark gray with a
    /// hint of the color, as native notes apps do (a full dark color looked muddy).
    var background: NSColor {
        let (light, dark) = hexes
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        }
    }

    /// The note's color at full strength: the system color of that hue (bubbles, color
    /// swatches, the dot on the card). Adapts to dark mode like any system color.
    var accent: NSColor {
        switch self {
        case .yellow: .systemYellow
        case .orange: .systemOrange
        case .pink: .systemPink
        case .purple: .systemPurple
        case .blue: .systemBlue
        case .green: .systemGreen
        case .gray: .systemGray
        }
    }

    /// A darker shade of `accent`, readable on a light background (the letter of a closed
    /// note's bubble).
    var ink: NSColor {
        accent.blended(withFraction: self == .yellow ? 0.45 : 0.3, of: .black) ?? accent
    }

    var displayName: String {
        switch self {
        case .yellow: "Amarelo"
        case .orange: "Laranja"
        case .pink: "Rosa"
        case .purple: "Roxo"
        case .blue: "Azul"
        case .green: "Verde"
        case .gray: "Cinza"
        }
    }

    /// Small filled circle for menus, drawn in the current appearance.
    func swatch(diameter: CGFloat = 12) -> NSImage {
        let fill = accent
        let image = NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            fill.setFill()
            circle.fill()
            NSColor.separatorColor.setStroke()
            circle.lineWidth = 1
            circle.stroke()
            return true
        }
        image.accessibilityDescription = displayName
        return image
    }

    private var hexes: (light: UInt32, dark: UInt32) {
        switch self {
        case .yellow: (0xFFF6B8, 0x3A3524)
        case .orange: (0xFFE2C4, 0x3C2F24)
        case .pink: (0xFFDBE7, 0x3D2A32)
        case .purple: (0xECE3FF, 0x332C42)
        case .blue: (0xDBEBFF, 0x25303F)
        case .green: (0xDDF3D5, 0x27352A)
        case .gray: (0xEFEFF1, 0x2D2D30)
        }
    }
}

nonisolated extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
