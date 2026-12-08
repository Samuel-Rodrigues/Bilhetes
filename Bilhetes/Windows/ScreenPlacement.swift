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
    static let defaultCardSize = CGSize(width: 240, height: 220)
    static let cardMinSize = CGSize(width: 180, height: 120)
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
    }

    /// Where every bubble and every open card goes. Bubbles line up from `corner` of `screen`
    /// (a visible frame, so the menu bar and the Dock are left alone): down from a top corner,
    /// up from a bottom one; a full column continues beside it, toward the middle. The open
    /// cards line up the same way in a column beside the bubbles, in `cardSizes` order, each
    /// with its own size (aligned on the bubble side); a card that does not fit starts a new
    /// column further in, past the widest card of the column before.
    static func desk(
        bubbleCount: Int,
        cardSizes: [CGSize],
        diameter: CGFloat,
        corner: BubbleCorner,
        in screen: CGRect
    ) -> Desk {
        let usableHeight = max(screen.height - 2 * bubbleMargin, 0)
        let step = diameter + bubbleSpacing
        let perColumn = max(1, Int((usableHeight + bubbleSpacing) / step))
        let bubbleCount = max(bubbleCount, 0)

        func x(offset: CGFloat, width: CGFloat) -> CGFloat {
            corner.isLeft ? screen.minX + offset : screen.maxX - offset - width
        }
        func y(offset: CGFloat, height: CGFloat) -> CGFloat {
            corner.isTop ? screen.maxY - bubbleMargin - offset - height : screen.minY + bubbleMargin + offset
        }

        let bubbles = (0..<bubbleCount).map { index in
            let column = CGFloat(index / perColumn)
            let row = CGFloat(index % perColumn)
            return CGRect(
                x: x(offset: bubbleMargin + column * step, width: diameter),
                y: y(offset: row * step, height: diameter),
                width: diameter,
                height: diameter
            )
        }

        let bubbleColumns = (bubbleCount + perColumn - 1) / perColumn
        let cardsStart = bubbleColumns == 0
            ? bubbleMargin
            : bubbleMargin + CGFloat(bubbleColumns) * step - bubbleSpacing + cardGap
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
                y: y(offset: used, height: height),
                width: size.width,
                height: height
            ))
            columnWidth = max(columnWidth, size.width)
            used += height + bubbleSpacing
        }
        return Desk(bubbles: bubbles, cards: cards)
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
