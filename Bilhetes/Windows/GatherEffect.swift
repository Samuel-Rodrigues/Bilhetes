import AppKit
import QuartzCore

/// The whole group going into its single bubble (minimized, or folded when the pointer
/// leaves) and coming back out of it (decision of 09/12/2026): pictures of the bubbles, cards
/// and "+" fly into the bubble, shrinking and fading, or grow out of it, so the user sees
/// where everything went and where it comes from. Like `GenieEffect`: a short-lived
/// transparent window with Core Animation (no timers); the real windows are hidden meanwhile.
/// Off with Reduce Motion.
///
/// - The pieces go one after another, nearest to the bubble first, like a funnel.
/// - Going in, everything moves together into the bubble, which then gives a soft ripple.
///   Coming out is a light spring, so things land in place.
/// - The bar turns into the bubble (and back) in the same time (`duration`).
/// - A new effect ends the one under way at once (the pointer can come back mid-way).
@MainActor
enum GatherEffect {
    /// Time of each piece's flight; the bar's change of shape takes the same.
    static let duration: CFTimeInterval = 0.3
    /// The last piece leaves this much after the first.
    static let stagger: CFTimeInterval = 0.06
    private static let rippleDuration: CFTimeInterval = 0.32

    static var isEnabled: Bool {
        GenieEffect.isEnabled
    }

    /// Into the bubble: starts at once (a stronger ease-in left the cards still while the
    /// bar was already shrinking) and settles into it. The bar shrinks with the same curve.
    static let gatherTiming = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.6, 1)
    /// The bar growing out of the bubble: fast, then easing into place, like the spring.
    static let spreadTiming = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.3, 1)

    struct Piece {
        let image: CGImage
        let frame: CGRect
    }

    /// Picture of `window` as it is now (cards with their rounded corners). Bubbles and the
    /// "+" are glass, which pictures leave blank: their drawing (`GlassFaceView`, with its
    /// light base) is taken instead.
    static func piece(of window: NSWindow) -> Piece? {
        guard window.frame.width > 1 else { return nil }
        if !(window is NoteWindow), let face = window.contentView?.firstDescendant(of: GlassFaceView.self) {
            guard let image = GenieEffect.snapshot(of: face, cornerRadius: 0) else { return nil }
            return Piece(image: image, frame: window.convertToScreen(face.convert(face.bounds, to: nil)))
        }
        guard let image = GenieEffect.snapshot(of: window, cornerRadius: 12) else { return nil }
        return Piece(image: image, frame: window.frame)
    }

    private static var active: (overlay: NSPanel, finish: @MainActor () -> Void)?

    /// Ends the effect under way now (its completion runs).
    static func finishActive() {
        guard let current = active else { return }
        active = nil
        current.finish()
        current.overlay.orderOut(nil)
        current.overlay.close()
    }

    /// Plays the effect: `gathering` flies `pieces` into `bubble`; otherwise out of it to
    /// their frames. When this returns the overlay is on screen, so the caller can hide the
    /// real windows (gathering) without a blink. `completion` runs at the end, just before
    /// the overlay goes, so revealed windows (coming out) take over without a blink.
    static func run(_ pieces: [Piece], bubble: CGRect, gathering: Bool, completion: @escaping @MainActor () -> Void) {
        finishActive()
        guard !pieces.isEmpty else {
            completion()
            return
        }
        // Room for the shadows and the ripple around the bubble.
        let area = pieces.reduce(bubble.insetBy(dx: -bubble.width * 0.3, dy: -bubble.height * 0.3)) { $0.union($1.frame) }
            .insetBy(dx: -12, dy: -12)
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
        let now = CACurrentMediaTime()

        // Nearest to the bubble first, going in and coming out.
        let ordered = pieces.sorted { distance($0.frame, bubble) < distance($1.frame, bubble) }
        var total = duration
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, piece) in ordered.enumerated() {
            let delay = ordered.count > 1 ? stagger * Double(index) / Double(ordered.count - 1) : 0
            let layer = pieceLayer(piece, scale: scale, home: CGPoint(x: piece.frame.midX - area.minX, y: piece.frame.midY - area.minY))
            let shrink = min(bubble.width * 0.5 / max(piece.frame.width, 1), bubble.height * 0.5 / max(piece.frame.height, 1), 1)
            if gathering {
                total = max(total, delay + duration)
                animateIn(layer, to: target, shrink: shrink, begin: now + delay)
            } else {
                total = max(total, delay + animateOut(layer, from: target, shrink: shrink, begin: now + delay))
            }
            root.addSublayer(layer)
        }
        if gathering {
            root.addSublayer(ripple(around: bubble.offsetBy(dx: -area.minX, dy: -area.minY), begin: now + total - 0.06))
            total += rippleDuration - 0.06
        }
        overlay.orderFrontRegardless()
        CATransaction.commit()
        CATransaction.flush()

        active = (overlay, completion)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(total))
            guard let current = active, current.overlay === overlay else { return }
            active = nil
            current.finish()
            overlay.orderOut(nil)
            overlay.close()
        }
    }

    // MARK: Pieces

    private static func distance(_ frame: CGRect, _ bubble: CGRect) -> CGFloat {
        hypot(frame.midX - bubble.midX, frame.midY - bubble.midY)
    }

    private static func pieceLayer(_ piece: Piece, scale: CGFloat, home: CGPoint) -> CALayer {
        let layer = CALayer()
        layer.contents = piece.image
        layer.contentsScale = scale
        layer.bounds = CGRect(origin: .zero, size: piece.frame.size)
        layer.position = home
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.16
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: -2)
        return layer
    }

    /// Going in: accelerates into the bubble, shrinking, and dissolves at the end.
    private static func animateIn(_ layer: CALayer, to target: CGPoint, shrink: CGFloat, begin: CFTimeInterval) {
        let home = layer.position
        layer.position = target
        layer.transform = CATransform3DMakeScale(shrink, shrink, 1)
        layer.opacity = 0
        let position = CABasicAnimation(keyPath: "position")
        position.fromValue = NSValue(point: home)
        position.toValue = NSValue(point: target)
        let transform = CABasicAnimation(keyPath: "transform")
        transform.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
        transform.toValue = NSValue(caTransform3D: layer.transform)
        let opacity = CAKeyframeAnimation(keyPath: "opacity")
        opacity.values = [1, 1, 0]
        opacity.keyTimes = [0, 0.65, 1]
        for animation in [position, transform, opacity] as [CAAnimation] {
            animation.beginTime = begin
            animation.duration = duration
            animation.timingFunction = gatherTiming
            animation.fillMode = .backwards // Waits in place until its turn.
            layer.add(animation, forKey: nil)
        }
    }

    /// Coming out: a light spring from the bubble to its place, appearing on the way.
    /// Returns how long it takes to settle (the real windows replace the pictures only then,
    /// so they match to the pixel).
    @discardableResult
    private static func animateOut(_ layer: CALayer, from origin: CGPoint, shrink: CGFloat, begin: CFTimeInterval) -> CFTimeInterval {
        let position = CASpringAnimation(perceptualDuration: duration, bounce: 0.1)
        position.keyPath = "position"
        position.fromValue = NSValue(point: origin)
        position.toValue = NSValue(point: layer.position)
        let transform = CASpringAnimation(perceptualDuration: duration, bounce: 0.06)
        transform.keyPath = "transform"
        transform.fromValue = NSValue(caTransform3D: CATransform3DMakeScale(shrink, shrink, 1))
        transform.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0
        opacity.toValue = 1
        opacity.duration = duration * 0.45
        opacity.timingFunction = CAMediaTimingFunction(name: .easeOut)
        for spring in [position, transform] {
            spring.duration = spring.settlingDuration
        }
        for animation in [position, transform, opacity] as [CAAnimation] {
            animation.beginTime = begin
            animation.fillMode = .backwards
            layer.add(animation, forKey: nil)
        }
        return max(position.duration, transform.duration)
    }

    /// A ring that grows out of the bubble and fades: the bubble took everything in.
    private static func ripple(around bubble: CGRect, begin: CFTimeInterval) -> CALayer {
        let ring = CAShapeLayer()
        ring.bounds = CGRect(origin: .zero, size: bubble.size)
        ring.position = CGPoint(x: bubble.midX, y: bubble.midY)
        ring.path = CGPath(ellipseIn: ring.bounds.insetBy(dx: 1, dy: 1), transform: nil)
        ring.fillColor = nil
        ring.strokeColor = NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
        ring.lineWidth = 2
        ring.opacity = 0
        let grow = CABasicAnimation(keyPath: "transform")
        grow.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
        grow.toValue = NSValue(caTransform3D: CATransform3DMakeScale(1.45, 1.45, 1))
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        for animation in [grow, fade] {
            animation.beginTime = begin
            animation.duration = rippleDuration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.add(animation, forKey: nil)
        }
        return ring
    }
}
