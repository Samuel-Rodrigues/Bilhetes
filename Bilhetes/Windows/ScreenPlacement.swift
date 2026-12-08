import CoreGraphics

/// Pure frame arithmetic for note windows (global screen coordinates, y grows upward).
nonisolated enum ScreenPlacement {
    static let defaultNoteSize = CGSize(width: 240, height: 220)
    static let cascadeOffset: CGFloat = 24

    /// Puts a restored frame back on a screen: the screen it overlaps most, or `fallback`
    /// when it overlaps none. The frame is shrunk if needed and moved fully inside.
    static func fitted(_ frame: CGRect, visibleFrames: [CGRect], fallback: CGRect) -> CGRect {
        clamped(frame, inside: screen(for: frame, visibleFrames: visibleFrames, fallback: fallback))
    }

    /// The visible frame `frame` overlaps most, or `fallback` when it overlaps none.
    static func screen(for frame: CGRect, visibleFrames: [CGRect], fallback: CGRect) -> CGRect {
        visibleFrames
            .map { ($0, area($0.intersection(frame))) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?.0 ?? fallback
    }

    // MARK: Bubble dock

    /// Space between the bubbles and from the screen edges.
    static let bubbleMargin: CGFloat = 12
    static let bubbleSpacing: CGFloat = 10

    /// Frames for `count` bubbles lined up from `corner` of `screen` (a visible frame, so
    /// the menu bar and the Dock are left alone): down from a top corner, up from a bottom
    /// one. When a column is full, the next one starts beside it, toward the middle.
    static func bubbleDock(count: Int, diameter: CGFloat, corner: BubbleCorner, in screen: CGRect) -> [CGRect] {
        let step = diameter + bubbleSpacing
        let perColumn = max(1, Int((screen.height - 2 * bubbleMargin + bubbleSpacing) / step))
        return (0..<max(count, 0)).map { index in
            let column = CGFloat(index / perColumn)
            let row = CGFloat(index % perColumn)
            let x = corner.isLeft
                ? screen.minX + bubbleMargin + column * step
                : screen.maxX - bubbleMargin - diameter - column * step
            let y = corner.isTop
                ? screen.maxY - bubbleMargin - diameter - row * step
                : screen.minY + bubbleMargin + row * step
            return CGRect(x: x, y: y, width: diameter, height: diameter)
        }
    }

    // MARK: Bubble summary pill

    static let bubblePillMinWidth: CGFloat = 150
    static let bubblePillMaxWidth: CGFloat = 280

    /// Pill width for a text of `textWidth`: circle + text + end padding, within limits.
    static func bubblePillWidth(textWidth: CGFloat, diameter: CGFloat) -> CGFloat {
        min(max(diameter + ceil(textWidth) + 16, bubblePillMinWidth), bubblePillMaxWidth)
    }

    /// The hovered bubble grows toward the middle of the screen; the circle stays put. If there
    /// is no room on that side, it grows the other way; it never leaves the screen.
    static func bubblePill(circle: CGRect, width: CGFloat, in screen: CGRect) -> (frame: CGRect, extendsLeft: Bool) {
        var extendsLeft = circle.midX > screen.midX
        if extendsLeft, circle.maxX - width < screen.minX {
            extendsLeft = false
        } else if !extendsLeft, circle.minX + width > screen.maxX {
            extendsLeft = true
        }
        let x = extendsLeft ? circle.maxX - width : circle.minX
        return (CGRect(x: x, y: circle.minY, width: width, height: circle.height), extendsLeft)
    }

    /// The circle inside a pill (or the pill itself when it is just a circle).
    static func bubbleCircle(inPill pill: CGRect, extendsLeft: Bool) -> CGRect {
        let diameter = pill.height
        let x = extendsLeft ? pill.maxX - diameter : pill.minX
        return CGRect(x: x, y: pill.minY, width: diameter, height: diameter)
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
