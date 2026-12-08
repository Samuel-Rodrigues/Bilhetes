import AppKit

/// The app's floating surfaces (group bar, bubbles): Liquid Glass on macOS 26 and later, a
/// blurred material before. `host(_:cornerRadius:tint:)` wraps a drawing view; neither the
/// glass nor what it hosts takes clicks, so the view underneath (which handles the mouse)
/// still gets them.
enum Glass {
    static func host(_ content: NSView, cornerRadius: CGFloat, tint: NSColor? = nil) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = PassThroughGlassView()
            glass.cornerRadius = cornerRadius
            glass.tintColor = tint
            glass.contentView = content
            return glass
        }
        let material = PassThroughMaterialView()
        material.material = .popover
        material.blendingMode = .behindWindow
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerRadius = cornerRadius
        material.layer?.cornerCurve = .continuous
        material.layer?.masksToBounds = true
        let tintView = PassThroughView()
        tintView.wantsLayer = true
        tintView.frame = material.bounds
        tintView.autoresizingMask = [.width, .height]
        material.addSubview(tintView)
        content.frame = material.bounds
        content.autoresizingMask = [.width, .height]
        material.addSubview(content)
        setTint(tint, of: material)
        return material
    }

    static func setTint(_ tint: NSColor?, of host: NSView) {
        if #available(macOS 26.0, *), let glass = host as? NSGlassEffectView {
            glass.tintColor = tint
            return
        }
        guard let tintView = host.subviews.first else { return }
        host.effectiveAppearance.performAsCurrentDrawingAppearance {
            tintView.layer?.backgroundColor = tint?.withAlphaComponent(0.55).cgColor
        }
    }

    static func setCornerRadius(_ radius: CGFloat, of host: NSView) {
        if #available(macOS 26.0, *), let glass = host as? NSGlassEffectView {
            if glass.cornerRadius != radius { glass.cornerRadius = radius }
            return
        }
        host.layer?.cornerRadius = radius
    }
}

@available(macOS 26.0, *)
private final class PassThroughGlassView: NSGlassEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class PassThroughMaterialView: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Content of a glass surface: draws through `drawer` (set by its owner), never takes clicks.
final class GlassFaceView: NSView {
    var drawer: (CGRect) -> Void = { _ in }

    override var isFlipped: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        drawer(bounds)
    }
}
