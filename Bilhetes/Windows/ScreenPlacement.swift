import CoreGraphics

/// Pure frame arithmetic for note windows (global screen coordinates, y grows upward).
nonisolated enum ScreenPlacement {
    static let defaultNoteSize = CGSize(width: 240, height: 220)
    static let cascadeOffset: CGFloat = 24

    /// Puts a restored frame back on a screen: the screen it overlaps most, or `fallback`
    /// when it overlaps none. The frame is shrunk if needed and moved fully inside.
    static func fitted(_ frame: CGRect, visibleFrames: [CGRect], fallback: CGRect) -> CGRect {
        let best = visibleFrames
            .map { ($0, area($0.intersection(frame))) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?.0
        return clamped(frame, inside: best ?? fallback)
    }

    /// Frame for a new note: cascaded from `reference` (the note in front) or centered
    /// on the screen, skipping spots where another note already has the same top-left corner.
    static func newNoteFrame(
        size: CGSize = defaultNoteSize,
        after reference: CGRect?,
        visibleFrame: CGRect,
        existing: [CGRect]
    ) -> CGRect {
        var frame: CGRect
        if let reference {
            frame = CGRect(
                x: reference.minX + cascadeOffset,
                y: reference.maxY - cascadeOffset - size.height,
                width: size.width,
                height: size.height
            )
        } else {
            frame = CGRect(
                x: visibleFrame.midX - size.width / 2,
                y: visibleFrame.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
        }
        frame = clamped(frame, inside: visibleFrame)

        // Bounded so a screen full of notes cannot loop forever.
        for _ in 0..<50 where existing.contains(where: { sameTopLeft($0, frame) }) {
            var next = frame.offsetBy(dx: cascadeOffset, dy: -cascadeOffset)
            if next.maxX > visibleFrame.maxX || next.minY < visibleFrame.minY {
                // Ran off the screen: restart the cascade from the top-left corner.
                next.origin = CGPoint(
                    x: visibleFrame.minX + cascadeOffset,
                    y: visibleFrame.maxY - cascadeOffset - next.height
                )
            }
            frame = clamped(next, inside: visibleFrame)
        }
        return frame
    }

    static func clamped(_ frame: CGRect, inside bounds: CGRect) -> CGRect {
        let width = min(frame.width, bounds.width)
        let height = min(frame.height, bounds.height)
        let x = min(max(frame.minX, bounds.minX), bounds.maxX - width)
        let y = min(max(frame.minY, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func sameTopLeft(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 1 && abs(a.maxY - b.maxY) < 1
    }

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
