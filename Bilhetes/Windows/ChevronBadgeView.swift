import AppKit

/// Small disclosure badge on a bubble's corner that faces the cards: a white circle with a
/// chevron, as macOS sidebars use. It points to where the card opens while the card is
/// closed (›) and back while it is open (‹), and turns between the two.
final class ChevronBadgeView: NSView {
    static let size: CGFloat = 17

    private let chevron = NSImageView()
    private var pointsRight = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        chevron.imageScaling = .scaleNone
        chevron.wantsLayer = true
        addSubview(chevron)
        updateImage()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isFlipped: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil } // The bubble takes the clicks.

    /// `animated`: turns the chevron (half a turn) instead of switching at once.
    func point(right: Bool, animated: Bool) {
        guard right != pointsRight else { return }
        pointsRight = right
        guard animated, window != nil else {
            chevron.frameCenterRotation = angle
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.3, 0.5, 1) // A small overshoot.
            context.allowsImplicitAnimation = true
            chevron.animator().frameCenterRotation = angle
        }
    }

    private var angle: CGFloat { pointsRight ? 0 : 180 }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Set the frame unrotated, then turn it back (a rotated view's frame is its bounding box).
        chevron.frameCenterRotation = 0
        chevron.frame = bounds
        chevron.frameCenterRotation = angle
    }

    private func updateImage() {
        let configuration = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor.secondaryLabelColor]))
        chevron.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1.5
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.set()
        NSColor.white.setFill()
        circle.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.1).setStroke()
        circle.lineWidth = 0.5
        circle.stroke()
    }
}
