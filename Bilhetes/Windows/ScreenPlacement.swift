import CoreGraphics

/// Pure frame arithmetic for bubbles and cards (global screen coordinates, y grows upward).
nonisolated enum ScreenPlacement {
    /// The visible frame `frame` overlaps most, or `fallback` when it overlaps none.
    static func screen(for frame: CGRect, visibleFrames: [CGRect], fallback: CGRect) -> CGRect {
        visibleFrames
            .map { ($0, area($0.intersection(frame))) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?.0 ?? fallback
    }

    // MARK: Bubbles and cards

    /// Space from the screen edges, between bubbles and between cards.
    static let bubbleMargin: CGFloat = 12
    static let bubbleSpacing: CGFloat = 10
    /// Space between the bubble column and the card column.
    static let cardGap: CGFloat = 12
    /// Size of a new card; each card keeps its own size after it is resized.
    static let defaultCardSize = CGSize(width: 240, height: 96)
    static let cardMinSize = CGSize(width: 180, height: 80)
    /// Cards grow with their text up to this height; past it the text scrolls.
    static let cardMaxFittedHeight: CGFloat = 480
    /// Below the text of a card.
    static let cardBottomPadding: CGFloat = 14

    /// Card height that fits text `textHeight` tall under a header `headerHeight` tall.
    static func fittedCardHeight(textHeight: CGFloat, headerHeight: CGFloat) -> CGFloat {
        min(max(ceil(headerHeight + textHeight + cardBottomPadding), cardMinSize.height), cardMaxFittedHeight)
    }
    static let cardMaxWidth: CGFloat = 640

    /// A saved card size within the limits (`.zero` or missing parts take the default).
    static func cardSize(_ saved: CGSize) -> CGSize {
        CGSize(
            width: saved.width > 0 ? min(max(saved.width, cardMinSize.width), cardMaxWidth) : defaultCardSize.width,
            height: saved.height > 0 ? max(saved.height, cardMinSize.height) : defaultCardSize.height
        )
    }

    nonisolated struct Desk: Equatable {
        var bubbles: [CGRect]
        var cards: [CGRect]
        /// The group bar, first at the anchor, as wide as the bubbles and the open cards
        /// (`nil` without one).
        var bar: CGRect?

        /// Bottom of the lowest frame (`top` when there is nothing).
        func lowestY(below top: CGFloat) -> CGFloat {
            (bubbles + cards + [bar].compactMap { $0 }).map(\.minY).min() ?? top
        }
    }

    /// Smallest size of the group bar (close, minimize, keep on top); with cards open it
    /// stretches over them.
    static let groupBarSize = CGSize(width: 250, height: 30)

    /// Where every bubble and every open card goes. The group always reads from the top down
    /// (decision of 08/12/2026): the bar first, the bubbles below it, the open cards beside
    /// them. `anchor` is the group's top outer corner (by default `corner` of `screen`, a
    /// visible frame, so the menu bar and the Dock are left alone); `corner` says which way it
    /// grows sideways: to the right from a left corner, to the left from a right one. A full
    /// bubble column continues beside it, toward the middle. The open cards line up in
    /// `cardSizes` order, each with its own size (aligned on the bubble side); a card that
    /// does not fit starts a new column further in, past the widest card of the column before.
    ///
    /// Near the bottom of the screen (or in a bottom corner) the group moves up just enough
    /// for all of it to fit above the bottom edge.
    static func desk(
        bubbleCount: Int,
        cardSizes: [CGSize],
        diameter: CGFloat,
        slotWidth: CGFloat? = nil,
        slotSpacing: CGFloat = bubbleSpacing,
        corner: BubbleCorner,
        anchor requestedAnchor: CGPoint? = nil,
        bar: CGSize = .zero,
        in screen: CGRect
    ) -> Desk {
        // `slotWidth`: mini cards are wider than tall; bubbles are as wide as their diameter.
        let slotWidth = slotWidth ?? diameter
        let requested = clampedAnchor(requestedAnchor ?? cornerAnchor(corner, in: screen), in: screen)
        let top = screen.maxY - bubbleMargin
        // How tall the group is when it has the whole screen height...
        let natural = deskDown(bubbleCount: bubbleCount, cardSizes: cardSizes, diameter: diameter, slotWidth: slotWidth, slotSpacing: slotSpacing, corner: corner,
                               anchor: CGPoint(x: requested.x, y: top), bar: bar, in: screen)
        let height = top - natural.lowestY(below: top)
        // ...decides how high it must start to end above the bottom edge.
        let anchorY = min(max(requested.y, screen.minY + bubbleMargin + height), top)
        return deskDown(bubbleCount: bubbleCount, cardSizes: cardSizes, diameter: diameter, slotWidth: slotWidth, slotSpacing: slotSpacing, corner: corner,
                        anchor: CGPoint(x: requested.x, y: anchorY), bar: bar, in: screen)
    }

    private static func deskDown(
        bubbleCount: Int,
        cardSizes: [CGSize],
        diameter: CGFloat,
        slotWidth: CGFloat,
        slotSpacing: CGFloat,
        corner: BubbleCorner,
        anchor: CGPoint,
        bar: CGSize,
        in screen: CGRect
    ) -> Desk {
        let totalHeight = max(anchor.y - screen.minY - bubbleMargin, 0)
        let hasBar = bar.width > 0 && bar.height > 0
        // The bar takes the first row; the bubbles and the cards start below it.
        let barRow = hasBar ? bar.height + bubbleSpacing : 0
        let usableHeight = max(totalHeight - barRow, 0)
        // `slotSpacing`: the gap between bubbles or mini cards in the column (cards keep theirs).
        let step = diameter + slotSpacing
        let columnStep = slotWidth + slotSpacing
        let perColumn = max(1, Int((usableHeight + slotSpacing) / step))
        let bubbleCount = max(bubbleCount, 0)

        func x(offset: CGFloat, width: CGFloat) -> CGFloat {
            corner.isLeft ? anchor.x + offset : anchor.x - offset - width
        }
        func y(offset: CGFloat, height: CGFloat) -> CGFloat {
            anchor.y - offset - height
        }

        let bubbles = (0..<bubbleCount).map { index in
            let column = CGFloat(index / perColumn)
            let row = CGFloat(index % perColumn)
            return CGRect(
                x: x(offset: column * columnStep, width: slotWidth),
                y: y(offset: barRow + row * step, height: diameter),
                width: slotWidth,
                height: diameter
            )
        }

        let bubbleColumns = (bubbleCount + perColumn - 1) / perColumn
        let columnsWidth = bubbleColumns == 0 ? 0 : CGFloat(bubbleColumns) * columnStep - slotSpacing
        let cardsStart = columnsWidth == 0 ? 0 : columnsWidth + cardGap
        var cards: [CGRect] = []
        var columnStart = cardsStart
        var columnWidth: CGFloat = 0
        var used: CGFloat = 0
        for requested in cardSizes {
            let size = cardSize(requested)
            let height = min(size.height, max(usableHeight, cardMinSize.height))
            if used > 0, used + height > usableHeight {
                columnStart += columnWidth + bubbleSpacing
                columnWidth = 0
                used = 0
            }
            cards.append(CGRect(
                x: x(offset: columnStart, width: size.width),
                y: y(offset: barRow + used, height: height),
                width: size.width,
                height: height
            ))
            columnWidth = max(columnWidth, size.width)
            used += height + bubbleSpacing
        }
        // The bar spans everything below it: easy to grab and drag the whole group.
        let groupWidth = max(columnsWidth, cards.isEmpty ? 0 : columnStart + columnWidth)
        let barWidth = max(bar.width, groupWidth)
        let barFrame = hasBar
            ? CGRect(x: x(offset: 0, width: barWidth), y: y(offset: 0, height: bar.height), width: barWidth, height: bar.height)
            : nil
        return Desk(bubbles: bubbles, cards: cards, bar: barFrame)
    }

    /// The single bubble a minimized group shrinks into, at the anchor (kept on the screen).
    static func minimizedBubble(diameter: CGFloat, corner: BubbleCorner, anchor requestedAnchor: CGPoint?, in screen: CGRect) -> CGRect {
        let anchor = clampedAnchor(requestedAnchor ?? cornerAnchor(corner, in: screen), in: screen)
        return CGRect(
            x: corner.isLeft ? anchor.x : anchor.x - diameter,
            y: max(anchor.y - diameter, screen.minY + bubbleMargin),
            width: diameter,
            height: diameter
        )
    }

    // MARK: Moving the group

    /// A dropped group sticks to a screen edge it ends up closer than this to.
    static let magnetDistance: CGFloat = 32

    /// The outer corner of the first bubble when the group sits in `corner` of `screen`.
    static func cornerAnchor(_ corner: BubbleCorner, in screen: CGRect) -> CGPoint {
        CGPoint(
            x: corner.isLeft ? screen.minX + bubbleMargin : screen.maxX - bubbleMargin,
            y: corner.isTop ? screen.maxY - bubbleMargin : screen.minY + bubbleMargin
        )
    }

    static func clampedAnchor(_ anchor: CGPoint, in screen: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(anchor.x, screen.minX + bubbleMargin), max(screen.maxX - bubbleMargin, screen.minX + bubbleMargin)),
            y: min(max(anchor.y, screen.minY + bubbleMargin), max(screen.maxY - bubbleMargin, screen.minY + bubbleMargin))
        )
    }

    /// Where the group goes when it is dropped with its first element (the bar) at `bubble`:
    /// kept on the screen, pulled to an edge within `magnetDistance`, growing sideways toward
    /// the middle of the screen (cards to the right in the left half), and always downward
    /// from its top.
    static func droppedGroup(firstBubble bubble: CGRect, in screen: CGRect) -> (anchor: CGPoint, corner: BubbleCorner) {
        let minX = screen.minX + bubbleMargin
        let maxX = screen.maxX - bubbleMargin - bubble.width
        let minY = screen.minY + bubbleMargin
        let maxY = screen.maxY - bubbleMargin - bubble.height
        var x = min(max(bubble.minX, minX), max(maxX, minX))
        var y = min(max(bubble.minY, minY), max(maxY, minY))
        if x - minX < magnetDistance { x = minX } else if maxX - x < magnetDistance { x = maxX }
        if y - minY < magnetDistance { y = minY } else if maxY - y < magnetDistance { y = maxY }
        let placed = CGRect(x: x, y: y, width: bubble.width, height: bubble.height)

        let left = placed.midX < screen.midX
        let corner: BubbleCorner = left ? .topLeft : .topRight
        return (CGPoint(x: left ? placed.minX : placed.maxX, y: placed.maxY), corner)
    }

    /// Index of the slot whose center is closest to `point` (0 when there are none).
    static func nearestSlot(to point: CGPoint, in slots: [CGRect]) -> Int {
        slots.indices.min { a, b in
            hypot(slots[a].midX - point.x, slots[a].midY - point.y) < hypot(slots[b].midX - point.x, slots[b].midY - point.y)
        } ?? 0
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

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
