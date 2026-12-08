import AppKit

/// Sticky-note palette. Each color has a light and a dark variant.
nonisolated enum NoteColor: String, Codable, CaseIterable, Sendable {
    case yellow, orange, pink, purple, blue, green, gray

    /// Background of the note, following the system appearance.
    var background: NSColor {
        let (light, dark) = hexes
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        }
    }

    /// Tint of the note's bubble glass: the system color of the same hue (the alpha sets how
    /// strongly the glass takes it).
    var glassTint: NSColor {
        let base: NSColor = switch self {
        case .yellow: .systemYellow
        case .orange: .systemOrange
        case .pink: .systemPink
        case .purple: .systemPurple
        case .blue: .systemBlue
        case .green: .systemGreen
        case .gray: .systemGray
        }
        return base.withAlphaComponent(0.85)
    }

    /// The note's color laid over the bubble's glass: the card color, partly see-through.
    var glassFill: NSColor {
        let (light, dark) = hexes
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light).withAlphaComponent(isDark ? 0.8 : 0.75)
        }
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
        let fill = background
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
        case .yellow: (0xFFF4A8, 0x5C5222)
        case .orange: (0xFFD8A8, 0x5E4022)
        case .pink: (0xFFC9DE, 0x5A2C3E)
        case .purple: (0xE2D4FF, 0x3F3460)
        case .blue: (0xC9E4FF, 0x233F5C)
        case .green: (0xCFF2C4, 0x2B4A2A)
        case .gray: (0xE6E6E6, 0x3A3A3C)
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
