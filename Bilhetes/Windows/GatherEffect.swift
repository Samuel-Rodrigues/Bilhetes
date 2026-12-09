import AppKit
import QuartzCore

/// The whole group going into its single bubble (minimized, or folded when the pointer
/// leaves) and coming back out of it (decision of 09/12/2026): pictures of the bubbles, cards
/// and "+" shrink and fly into the bubble, fading, or grow out of it, so the user sees where
/// everything went and where it comes from. Like `GenieEffect`: a short-lived transparent
/// window with Core Animation (no timers); the real windows are hidden meanwhile. Off with
/// Reduce Motion.
@MainActor
enum GatherEffect {
    static let duration: CFTimeInterval = 0.28

    static var isEnabled: Bool {
        GenieEffect.isEnabled
    }

    struct Piece {
        let image: CGImage
        let frame: CGRect
    }

    /// Picture of `window` as it is now (cards with their rounded corners).
    static func piece(of window: NSWindow) -> Piece? {
        let radius: CGFloat = window is NoteWindow ? 12 : 0
        guard window.frame.width > 1, let image = GenieEffect.snapshot(of: window, cornerRadius: radius) else { return nil }
        return Piece(image: image, frame: window.frame)
    }

    /// Plays the effect: `gathering` flies `pieces` into `bubble`; otherwise out of it to
    /// their frames. `completion` runs at the end.
    static func run(_ pieces: [Piece], bubble: CGRect, gathering: Bool, completion: @escaping @MainActor () -> Void) {
        guard !pieces.isEmpty else {
            completion()
            return
        }
        let area = pieces.reduce(bubble) { $0.union($1.frame) }.insetBy(dx: -12, dy: -12)
        let overlay = NSPanel(contentRect: area, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.hasShadow = false
        overlay.ignoresMouseEvents = true
        overlay.isReleasedWhenClosed = false
        overlay.level = .floating
        overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let host = NSView(frame: CGRect(origin: .zero, size: area.size))
        host.wantsLayer = true
        overlay.contentView = host
        guard let root = host.layer else {
            completion()
            return
        }
        let scale = NSScreen.screens.first { $0.frame.intersects(area) }?.backingScaleFactor ?? 2
        let target = CGPoint(x: bubble.midX - area.minX, y: bubble.midY - area.minY)
        let timing = CAMediaTimingFunction(name: gathering ? .easeIn : .easeOut)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                overlay.orderOut(nil)
                overlay.close()
                completion()
            }
        }
        for piece in pieces {
            let layer = CALayer()
            layer.contents = piece.image
            layer.contentsScale = scale
            layer.bounds = CGRect(origin: .zero, size: piece.frame.size)
            layer.shadowColor = NSColor.black.cgColor
            layer.shadowOpacity = 0.16
            layer.shadowRadius = 6
            layer.shadowOffset = CGSize(width: 0, height: -2)
            let home = CGPoint(x: piece.frame.midX - area.minX, y: piece.frame.midY - area.minY)
            // Small enough to vanish into the bubble, whatever the size of the piece.
            let shrink = min(bubble.width * 0.6 / max(piece.frame.width, 1), bubble.height * 0.6 / max(piece.frame.height, 1), 1)
            let small = CATransform3DMakeScale(shrink, shrink, 1)
            let (fromPosition, toPosition) = gathering ? (home, target) : (target, home)
            let (fromTransform, toTransform) = gathering ? (CATransform3DIdentity, small) : (small, CATransform3DIdentity)
            let (fromOpacity, toOpacity): (Float, Float) = gathering ? (1, 0) : (0, 1)
            layer.position = toPosition
            layer.transform = toTransform
            layer.opacity = toOpacity

            let position = CABasicAnimation(keyPath: "position")
            position.fromValue = NSValue(point: fromPosition)
            position.toValue = NSValue(point: toPosition)
            let transform = CABasicAnimation(keyPath: "transform")
            transform.fromValue = NSValue(caTransform3D: fromTransform)
            transform.toValue = NSValue(caTransform3D: toTransform)
            // The picture stays solid most of the way and dissolves at the bubble end.
            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [fromOpacity, 0.9, toOpacity]
            opacity.keyTimes = gathering ? [0, 0.6, 1] : [0, 0.4, 1]
            for animation in [position, transform, opacity] as [CAAnimation] {
                animation.duration = duration
                animation.timingFunction = timing
                layer.add(animation, forKey: nil)
            }
            root.addSublayer(layer)
        }
        overlay.orderFrontRegardless()
        CATransaction.commit()
    }
}
