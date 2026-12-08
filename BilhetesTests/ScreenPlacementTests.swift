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

    @Test func bottomCornerStacksUpward() {
        let layout = desk(2, [200, 150], .bottomLeft)
        #expect(layout.bubbles[0].minY == main.minY + m)
        #expect(layout.bubbles[1].minY == main.minY + m + d + gap)
        #expect(layout.cards[0].minY == main.minY + m)
        #expect(layout.cards[1].minY == main.minY + m + 200 + gap)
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
