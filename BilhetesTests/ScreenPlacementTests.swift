import CoreGraphics
import Testing
@testable import Bilhetes

@Suite struct ScreenPlacementTests {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let right = CGRect(x: 1440, y: 0, width: 1920, height: 1055)

    @Test func bubbleOnTheSecondScreenUsesThatScreen() {
        let bubble = CGRect(x: 3000, y: 900, width: 52, height: 52)
        #expect(ScreenPlacement.screen(for: bubble, visibleFrames: [main, right], fallback: main) == right)
    }

    // MARK: Bubbles and cards

    let d: CGFloat = 52
    let m = ScreenPlacement.bubbleMargin
    let gap = ScreenPlacement.bubbleSpacing
    let w = ScreenPlacement.defaultCardSize.width
    let cardsX = ScreenPlacement.bubbleMargin + 52 + ScreenPlacement.cardGap

    /// Cards of the default width with these heights.
    func desk(_ bubbles: Int, _ heights: [CGFloat], _ corner: BubbleCorner, in screen: CGRect? = nil) -> ScreenPlacement.Desk {
        desk(bubbles, sizes: heights.map { CGSize(width: w, height: $0) }, corner, in: screen)
    }

    func desk(_ bubbles: Int, sizes: [CGSize], _ corner: BubbleCorner, in screen: CGRect? = nil) -> ScreenPlacement.Desk {
        ScreenPlacement.desk(bubbleCount: bubbles, cardSizes: sizes, diameter: d, corner: corner, in: screen ?? main)
    }

    @Test func bubblesLineUpDownTheLeftEdgeAndCardsGoBesideThem() {
        let layout = desk(3, [200, 150], .topLeft)
        #expect(layout.bubbles == [
            CGRect(x: m, y: main.maxY - m - d, width: d, height: d),
            CGRect(x: m, y: main.maxY - m - 2 * d - gap, width: d, height: d),
            CGRect(x: m, y: main.maxY - m - 3 * d - 2 * gap, width: d, height: d),
        ])
        #expect(layout.cards == [
            CGRect(x: cardsX, y: main.maxY - m - 200, width: w, height: 200),
            CGRect(x: cardsX, y: main.maxY - m - 200 - gap - 150, width: w, height: 150),
        ])
    }

    @Test func rightCornerMirrorsTheColumns() {
        let layout = desk(1, [200], .topRight)
        #expect(layout.bubbles[0].maxX == main.maxX - m)
        #expect(layout.cards[0].maxX == main.maxX - cardsX)
    }

    @Test func bottomCornerKeepsTheTopDownOrderAboveTheBottomEdge() {
        let layout = desk(2, [200, 150], .bottomLeft)
        // Same order as from the top: first bubble highest, cards going down...
        #expect(layout.bubbles[0].minY > layout.bubbles[1].minY)
        #expect(layout.cards[0].minY > layout.cards[1].minY)
        // ...and the lowest thing sits on the bottom margin.
        #expect(min(layout.bubbles[1].minY, layout.cards[1].minY) == main.minY + m)
    }

    @Test func cardsThatDoNotFitStartANewColumnFurtherIn() {
        let layout = desk(1, [500, 500], .topLeft)
        #expect(layout.cards[1].minX == layout.cards[0].maxX + gap)
        #expect(layout.cards[1].maxY == layout.cards[0].maxY)
    }

    @Test func cardHeightsStayBetweenTheMinimumAndTheScreen() {
        let layout = desk(1, [10, 5000], .topLeft)
        #expect(layout.cards[0].height == ScreenPlacement.cardMinSize.height)
        #expect(layout.cards[1].height == main.height - 2 * m)
    }

    @Test func eachCardKeepsItsOwnSizeAlignedOnTheBubbleSide() {
        let left = desk(1, sizes: [CGSize(width: 400, height: 300), CGSize(width: 200, height: 150)], .topLeft)
        #expect(left.cards.map(\.size) == [CGSize(width: 400, height: 300), CGSize(width: 200, height: 150)])
        #expect(left.cards[0].minX == cardsX)
        #expect(left.cards[1].minX == cardsX)

        let right = desk(1, sizes: [CGSize(width: 400, height: 300), CGSize(width: 200, height: 150)], .topRight)
        #expect(right.cards[0].maxX == main.maxX - cardsX)
        #expect(right.cards[1].maxX == main.maxX - cardsX)
    }

    @Test func nextColumnStartsPastTheWidestCard() {
        let sizes = [CGSize(width: 200, height: 400), CGSize(width: 450, height: 400), CGSize(width: 300, height: 400)]
        let layout = desk(1, sizes: sizes, .topLeft)
        #expect(layout.cards[2].minX == cardsX + 450 + gap)
    }

    @Test func cardsFitTheirTextWithinLimits() {
        let header: CGFloat = 32
        let fitted = ScreenPlacement.fittedCardHeight(textHeight: 100, headerHeight: header)
        #expect(fitted == header + 100 + ScreenPlacement.cardBottomPadding)
        #expect(ScreenPlacement.fittedCardHeight(textHeight: 5, headerHeight: header) == ScreenPlacement.cardMinSize.height)
        #expect(ScreenPlacement.fittedCardHeight(textHeight: 2000, headerHeight: header) == ScreenPlacement.cardMaxFittedHeight)
    }

    @Test func savedSizesStayWithinLimits() {
        #expect(ScreenPlacement.cardSize(.zero) == ScreenPlacement.defaultCardSize)
        #expect(ScreenPlacement.cardSize(CGSize(width: 50, height: 50)) == ScreenPlacement.cardMinSize)
        #expect(ScreenPlacement.cardSize(CGSize(width: 2000, height: 300)).width == ScreenPlacement.cardMaxWidth)
        #expect(ScreenPlacement.cardSize(CGSize(width: 320, height: 410)) == CGSize(width: 320, height: 410))
    }

    @Test(arguments: BubbleCorner.allCases)
    func everythingStaysOnScreenWithoutOverlapping(corner: BubbleCorner) {
        let sizes = [CGSize(width: 240, height: 220), CGSize(width: 400, height: 300), CGSize(width: 180, height: 180),
                     CGSize(width: 520, height: 400), CGSize(width: 260, height: 260), CGSize(width: 300, height: 220)]
        let layout = desk(30, sizes: sizes, corner)
        let all = layout.bubbles + layout.cards
        for (index, frame) in all.enumerated() {
            #expect(main.contains(frame))
            for other in all[(index + 1)...] {
                #expect(!frame.intersects(other))
            }
        }
    }

    @Test func manyBubblesPushTheCardsFurtherIn() {
        let short = CGRect(x: 0, y: 0, width: 1200, height: 2 * m + 3 * d + 2 * gap) // 3 bubbles per column
        let layout = desk(4, [100], .topLeft, in: short)
        #expect(layout.bubbles[3].minX == m + d + gap)
        #expect(layout.cards[0].minX == layout.bubbles[3].maxX + ScreenPlacement.cardGap)
    }

    // MARK: Group bar

    @Test func barTakesTheFirstRowAndSpansTheBubblesAndCards() {
        let bar = ScreenPlacement.groupBarSize
        let layout = ScreenPlacement.desk(
            bubbleCount: 2, cardSizes: [CGSize(width: 240, height: 200), CGSize(width: 320, height: 150)],
            diameter: d, corner: .topLeft, bar: bar, in: main
        )
        let below = main.maxY - m - bar.height - gap
        #expect(layout.bubbles[0].maxY == below)
        #expect(layout.cards[0].maxY == below) // cards start below the bar too
        #expect(layout.cards[0].minX == m + d + ScreenPlacement.cardGap)
        // From the bubbles' edge to the far edge of the widest card.
        #expect(layout.bar == CGRect(x: m, y: main.maxY - m - bar.height, width: d + ScreenPlacement.cardGap + 320, height: bar.height))
    }

    @Test func barKeepsItsSmallestWidthWithoutCards() {
        let layout = ScreenPlacement.desk(bubbleCount: 3, cardSizes: [], diameter: d, corner: .topRight, bar: ScreenPlacement.groupBarSize, in: main)
        #expect(layout.bar?.width == ScreenPlacement.groupBarSize.width)
        #expect(layout.bar?.maxX == main.maxX - m)
    }

    @Test func barOverTwoCardColumnsReachesTheSecondOne() {
        let layout = ScreenPlacement.desk(
            bubbleCount: 1, cardSizes: [CGSize(width: 240, height: 500), CGSize(width: 260, height: 500)],
            diameter: d, corner: .topRight, bar: ScreenPlacement.groupBarSize, in: main
        )
        #expect(layout.bar?.minX == layout.cards[1].minX)
        #expect(layout.bar?.maxX == main.maxX - m)
    }

    @Test(arguments: BubbleCorner.allCases)
    func barStaysOnTheAnchorSideWithoutOverlapping(corner: BubbleCorner) {
        let layout = ScreenPlacement.desk(
            bubbleCount: 12, cardSizes: [CGSize(width: 240, height: 300), CGSize(width: 300, height: 400)],
            diameter: d, corner: corner, bar: ScreenPlacement.groupBarSize, in: main
        )
        let bar = try! #require(layout.bar)
        #expect(main.contains(bar))
        for frame in layout.bubbles + layout.cards {
            #expect(!frame.intersects(bar))
        }
    }

    @Test func minimizedGroupIsOneBubbleAtTheAnchor() {
        let corner = ScreenPlacement.minimizedBubble(diameter: d, corner: .bottomRight, anchor: nil, in: main)
        #expect(corner == CGRect(x: main.maxX - m - d, y: main.minY + m, width: d, height: d))
        let moved = ScreenPlacement.minimizedBubble(diameter: d, corner: .topLeft, anchor: CGPoint(x: 400, y: 600), in: main)
        #expect(moved == CGRect(x: 400, y: 600 - d, width: d, height: d))
    }

    // MARK: Moving the group

    @Test func groupDraggedElsewhereGrowsFromItsAnchor() {
        let anchor = CGPoint(x: 400, y: 700)
        let layout = ScreenPlacement.desk(
            bubbleCount: 2, cardSizes: [CGSize(width: 240, height: 200)],
            diameter: d, corner: .topLeft, anchor: anchor, in: main
        )
        #expect(layout.bubbles[0] == CGRect(x: 400, y: 700 - d, width: d, height: d))
        #expect(layout.bubbles[1].minY == 700 - 2 * d - gap)
        #expect(layout.cards[0] == CGRect(x: 400 + d + ScreenPlacement.cardGap, y: 500, width: 240, height: 200))
    }

    @Test func tallCardLowOnTheScreenLiftsTheGroup() {
        // Anchor low on the screen: the group moves up so the tall card ends on the bottom margin.
        let layout = ScreenPlacement.desk(
            bubbleCount: 1, cardSizes: [CGSize(width: 240, height: 600)],
            diameter: d, corner: .topLeft, anchor: CGPoint(x: 400, y: 300), in: main
        )
        #expect(layout.cards[0].minY == main.minY + m)
    }

    @Test func groupDroppedInTheMiddleStaysThere() {
        let bubble = CGRect(x: 300, y: 500, width: d, height: d)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: bubble, in: main)
        #expect(dropped.corner == .topLeft)
        #expect(dropped.anchor == CGPoint(x: 300, y: 552))
    }

    @Test func groupInTheRightHalfGrowsLeftAndAlwaysDown() {
        let bubble = CGRect(x: 1000, y: 200, width: d, height: d)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: bubble, in: main)
        #expect(dropped.corner == .topRight)
        #expect(dropped.anchor == CGPoint(x: 1000 + d, y: 200 + d))
    }

    @Test func groupDroppedLowMovesUpJustEnoughToFit() {
        let anchor = CGPoint(x: 400, y: 200) // only 188 pt of room below
        let layout = ScreenPlacement.desk(
            bubbleCount: 3, cardSizes: [CGSize(width: 240, height: 300)],
            diameter: d, corner: .topLeft, anchor: anchor, bar: ScreenPlacement.groupBarSize, in: main
        )
        let bar = try! #require(layout.bar)
        #expect(layout.lowestY(below: main.maxY) == main.minY + m)
        #expect(bar.maxY == main.minY + m + ScreenPlacement.groupBarSize.height + gap + 300)
        #expect(layout.cards[0].maxY < bar.minY) // the card is still below the bar
    }

    @Test func groupWithRoomBelowStaysWhereItWasDropped() {
        let anchor = CGPoint(x: 400, y: 700)
        let layout = ScreenPlacement.desk(
            bubbleCount: 2, cardSizes: [], diameter: d, corner: .topLeft, anchor: anchor,
            bar: ScreenPlacement.groupBarSize, in: main
        )
        #expect(layout.bar?.maxY == 700)
    }

    @Test func groupDroppedNearAnEdgeSticksToIt() {
        let bubble = CGRect(x: 30, y: 500, width: d, height: d) // 18 pt from the margin line
        let dropped = ScreenPlacement.droppedGroup(firstBubble: bubble, in: main)
        #expect(dropped.anchor.x == main.minX + m)
        #expect(dropped.anchor.y == 552) // not near the top: stays
    }

    @Test func groupDroppedIntoACornerIsTheCornerAnchor() {
        let bubble = CGRect(x: main.maxX - 70, y: main.maxY - 70, width: d, height: d)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: bubble, in: main)
        #expect(dropped.corner == .topRight)
        #expect(dropped.anchor == ScreenPlacement.cornerAnchor(.topRight, in: main))
    }

    @Test func groupDroppedOffTheScreenComesBack() {
        let bubble = CGRect(x: -300, y: 2000, width: d, height: d)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: bubble, in: main)
        #expect(dropped.anchor == ScreenPlacement.cornerAnchor(.topLeft, in: main))
    }

    @Test func liftedBubbleGoesToTheNearestSlot() {
        let slots = desk(4, [], .topLeft).bubbles
        #expect(ScreenPlacement.nearestSlot(to: CGPoint(x: slots[2].midX + 5, y: slots[2].midY - 8), in: slots) == 2)
        #expect(ScreenPlacement.nearestSlot(to: CGPoint(x: 600, y: 0), in: slots) == 3) // far below: the last one
        #expect(ScreenPlacement.nearestSlot(to: .zero, in: []) == 0)
    }

    @Test func smallMovesAreClicksAndLargerOnesAreDrags() {
        let start = CGPoint(x: 100, y: 100)
        #expect(!BubbleView.isDrag(from: start, to: CGPoint(x: 102, y: 102)))
        #expect(BubbleView.isDrag(from: start, to: CGPoint(x: 104, y: 100)))
    }

    @Test func miniCardsAreWiderSlotsAndPushTheCardsFurther() {
        let layout = ScreenPlacement.desk(
            bubbleCount: 2, cardSizes: [CGSize(width: 240, height: 200)],
            diameter: d, slotWidth: 200, corner: .topLeft, in: main
        )
        #expect(layout.bubbles.map(\.size) == [CGSize(width: 200, height: d), CGSize(width: 200, height: d)])
        #expect(layout.cards[0].minX == m + 200 + ScreenPlacement.cardGap)
        let right = ScreenPlacement.desk(bubbleCount: 1, cardSizes: [], diameter: d, slotWidth: 200, corner: .topRight, in: main)
        #expect(right.bubbles[0].maxX == main.maxX - m)
    }

    @Test func noBubblesNoCards() {
        let layout = desk(0, [], .topLeft)
        #expect(layout.bubbles.isEmpty && layout.cards.isEmpty)
    }

    // MARK: Bubble summary pill

    @Test func pillGrowsTowardTheMiddleOfTheScreen() {
        let leftCircle = CGRect(x: 100, y: 400, width: d, height: d)
        let left = ScreenPlacement.bubblePill(circle: leftCircle, width: 200, in: main)
        #expect(!left.extendsLeft)
        #expect(left.frame == CGRect(x: 100, y: 400, width: 200, height: d))

        let rightCircle = CGRect(x: 1300, y: 400, width: d, height: d)
        let right = ScreenPlacement.bubblePill(circle: rightCircle, width: 200, in: main)
        #expect(right.extendsLeft)
        #expect(right.frame.maxX == rightCircle.maxX)
        #expect(right.frame.width == 200)
    }

    @Test func circleStaysWhereItWasInsideThePill() {
        for circle in [CGRect(x: 100, y: 400, width: d, height: d), CGRect(x: 1300, y: 50, width: d, height: d)] {
            let pill = ScreenPlacement.bubblePill(circle: circle, width: 220, in: main)
            #expect(ScreenPlacement.bubbleCircle(inPill: pill.frame, extendsLeft: pill.extendsLeft) == circle)
        }
    }

    @Test func pillFlipsSidesInsteadOfLeavingTheScreen() {
        let narrow = CGRect(x: 0, y: 0, width: 300, height: 400)
        let circle = CGRect(x: 200, y: 100, width: d, height: d) // right half, but no room on the left for 280
        let pill = ScreenPlacement.bubblePill(circle: circle, width: 280, in: narrow)
        #expect(!pill.extendsLeft)
    }

    @Test func pillWidthStaysWithinLimits() {
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 10, diameter: d) == ScreenPlacement.bubblePillMinWidth)
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 900, diameter: d) == ScreenPlacement.bubblePillMaxWidth)
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 150, diameter: d) == d + 150 + 16)
    }
}
