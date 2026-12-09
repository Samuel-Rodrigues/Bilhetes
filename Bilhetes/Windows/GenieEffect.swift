import AppKit
import QuartzCore

/// "Genie" between a bubble (or mini card) and its card (decision of 08/12/2026), so the
/// user sees where a card comes from and where it goes. The card's picture is cut into
/// vertical slices that pour out of the bubble when the card opens and back into it when it
/// closes; the slices nearest the bubble lead, so the card narrows like a funnel, as when a
/// window goes into the Dock. Drawn in a short-lived transparent window above the cards
/// (the real card is hidden meanwhile), with Core Animation keyframes: no timers, no
/// private API. Off when Reduce Motion is on.
@MainActor
enum GenieEffect {
    static let duration: CFTimeInterval = 0.24
    static let sliceCount = 96
    private static let sampleCount = 24

    static var isEnabled: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Picture of the card as it is now, with the window's rounded corners.
    static func snapshot(of window: NSWindow, cornerRadius: CGFloat = 12) -> CGImage? {
        guard let view = window.contentView else { return nil }
        return snapshot(of: view, cornerRadius: cornerRadius)
    }

    /// Picture of `view` as it is now, clipped to `cornerRadius`.
    static func snapshot(of view: NSView, cornerRadius: CGFloat) -> CGImage? {
        guard view.bounds.width > 1, view.bounds.height > 1 else { return nil }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let raw = rep.cgImage,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: raw.width, height: raw.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        let scale = CGFloat(raw.width) / view.bounds.width
        let rect = CGRect(x: 0, y: 0, width: raw.width, height: raw.height)
        let radius = cornerRadius * scale
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        context.draw(raw, in: rect)
        return context.makeImage()
    }

    /// Plays the effect between `card` and `bubble` (screen frames). `opening` pours the card
    /// out of the bubble; otherwise it goes back in. `completion` runs at the end.
    static func run(
        image: CGImage,
        card: CGRect,
        bubble: CGRect,
        opening: Bool,
        over window: NSWindow,
        completion: @escaping @MainActor () -> Void
    ) {
        let area = card.union(bubble).insetBy(dx: -4, dy: -4)
        let overlay = NSPanel(contentRect: area, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.hasShadow = false
        overlay.ignoresMouseEvents = true
        overlay.isReleasedWhenClosed = false
        overlay.level = window.level
        overlay.collectionBehavior = window.collectionBehavior.union([.transient, .ignoresCycle])
        let host = NSView(frame: CGRect(origin: .zero, size: area.size))
        host.wantsLayer = true
        overlay.contentView = host
        guard let root = host.layer else {
            completion()
            return
        }

        let container = CALayer()
        container.frame = root.bounds
        container.shadowColor = NSColor.black.cgColor
        container.shadowOpacity = 0.18
        container.shadowRadius = 8
        container.shadowOffset = CGSize(width: 0, height: -3)
        root.addSublayer(container)

        let origin = area.origin
        let localCard = card.offsetBy(dx: -origin.x, dy: -origin.y)
        let localBubble = bubble.offsetBy(dx: -origin.x, dy: -origin.y)
        let scale = window.backingScaleFactor
        let times = (0...sampleCount).map { Double($0) / Double(sampleCount) }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                overlay.orderOut(nil)
                overlay.close()
                completion()
            }
        }
        for index in 0..<sliceCount {
            let slice = CALayer()
            slice.contents = image
            slice.contentsScale = scale
            slice.contentsRect = CGRect(x: CGFloat(index) / CGFloat(sliceCount), y: 0, width: 1 / CGFloat(sliceCount), height: 1)
            // Closing runs 0 → 1; opening plays the same path backwards.
            let frames = times.map { time in
                GenieGeometry.sliceFrame(
                    index: index, count: sliceCount, card: localCard, bubble: localBubble,
                    progress: opening ? 1 - time : time
                )
            }
            let last = frames[frames.count - 1]
            slice.bounds = CGRect(origin: .zero, size: last.size)
            slice.position = CGPoint(x: last.midX, y: last.midY)
            let position = CAKeyframeAnimation(keyPath: "position")
            position.values = frames.map { NSValue(point: CGPoint(x: $0.midX, y: $0.midY)) }
            let bounds = CAKeyframeAnimation(keyPath: "bounds")
            bounds.values = frames.map { NSValue(rect: CGRect(origin: .zero, size: $0.size)) }
            for animation in [position, bounds] {
                animation.keyTimes = times.map { NSNumber(value: $0) }
                animation.duration = duration
                animation.calculationMode = .linear
                slice.add(animation, forKey: animation.keyPath)
            }
            container.addSublayer(slice)
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = times.map { NSNumber(value: Float(GenieGeometry.opacity(progress: opening ? 1 - $0 : $0))) }
        fade.keyTimes = times.map { NSNumber(value: $0) }
        fade.duration = duration
        container.opacity = Float(GenieGeometry.opacity(progress: opening ? 0 : 1))
        container.add(fade, forKey: "opacity")
        overlay.orderFrontRegardless()
        CATransaction.commit()
    }

    #if DEBUG
    /// `-debugGenieProgress <0…1>` (Debug): the effect frozen at that moment over the first
    /// open card, to look at its shape. The overlay stays until the app quits.
    static func showFrozen(image: CGImage, card: CGRect, bubble: CGRect, progress: Double, over window: NSWindow) {
        let area = card.union(bubble).insetBy(dx: -4, dy: -4)
        let overlay = NSPanel(contentRect: area, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        overlay.isOpaque = false
        overlay.backgroundColor = .clear
        overlay.ignoresMouseEvents = true
        overlay.isReleasedWhenClosed = false
        overlay.level = window.level
        let host = NSView(frame: CGRect(origin: .zero, size: area.size))
        host.wantsLayer = true
        overlay.contentView = host
        for index in 0..<sliceCount {
            let frame = GenieGeometry.sliceFrame(
                index: index, count: sliceCount,
                card: card.offsetBy(dx: -area.minX, dy: -area.minY),
                bubble: bubble.offsetBy(dx: -area.minX, dy: -area.minY),
                progress: progress
            )
            let slice = CALayer()
            slice.contents = image
            slice.contentsScale = window.backingScaleFactor
            slice.contentsRect = CGRect(x: CGFloat(index) / CGFloat(sliceCount), y: 0, width: 1 / CGFloat(sliceCount), height: 1)
            slice.frame = frame
            host.layer?.addSublayer(slice)
        }
        frozen.append(overlay)
        overlay.orderFrontRegardless()
    }

    private static var frozen: [NSWindow] = []
    #endif
}

/// The shape of the genie at a moment (pure, tested).
nonisolated enum GenieGeometry {
    /// How far the far side of the card trails the side nearest the bubble.
    static let lag = 0.75

    /// Frame of slice `index` (of `count`, left to right) when the card is `progress` of the
    /// way into the bubble (0 = the card, 1 = the bubble).
    static func sliceFrame(index: Int, count: Int, card: CGRect, bubble: CGRect, progress: Double) -> CGRect {
        // Neighboring slices share an edge, so they stay joined while each moves at its pace.
        let minX = edgeX(at: Double(index) / Double(count), card: card, bubble: bubble, progress: progress)
        let maxX = edgeX(at: Double(index + 1) / Double(count), card: card, bubble: bubble, progress: progress)
        let squeeze = smoothstep(min(local(at: (Double(index) + 0.5) / Double(count), card: card, bubble: bubble, progress: progress) * 1.6, 1))
        let height = lerp(card.height, bubble.height * 0.9, squeeze)
        let midY = lerp(card.midY, bubble.midY, squeeze)
        // A hair of overlap hides seams.
        return CGRect(x: minX, y: midY - height / 2, width: max(maxX - minX, 0) + 0.5, height: height)
    }

    /// Progress of the point `position` (0 = left edge of the card, 1 = right edge): the side
    /// nearest the bubble starts first, the far side trails by `lag`.
    private static func local(at position: Double, card: CGRect, bubble: CGRect, progress: Double) -> Double {
        let distance = bubble.midX <= card.midX ? position : 1 - position
        return min(max(progress * (1 + lag) - distance * lag, 0), 1)
    }

    private static func edgeX(at position: Double, card: CGRect, bubble: CGRect, progress: Double) -> CGFloat {
        let travel = smoothstep(local(at: position, card: card, bubble: bubble, progress: progress))
        return lerp(card.minX + card.width * position, bubble.minX + bubble.width * position, travel)
    }

    /// The picture fades only at the bubble end, as it dissolves into it.
    static func opacity(progress: Double) -> Double {
        1 - smoothstep(min(max((progress - 0.8) / 0.2, 0), 1))
    }

    static func smoothstep(_ value: Double) -> Double {
        value * value * (3 - 2 * value)
    }

    private static func lerp(_ from: CGFloat, _ to: CGFloat, _ amount: Double) -> CGFloat {
        from + (to - from) * CGFloat(amount)
    }
}
