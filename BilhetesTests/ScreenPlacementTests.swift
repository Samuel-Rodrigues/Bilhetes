import CoreGraphics
import Testing
@testable import Bilhetes

@Suite struct ScreenPlacementTests {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let right = CGRect(x: 1440, y: 0, width: 1920, height: 1055)

    @Test func frameInsideAScreenIsKept() {
        let frame = CGRect(x: 100, y: 100, width: 240, height: 220)
        #expect(ScreenPlacement.fitted(frame, visibleFrames: [main, right], fallback: main) == frame)
    }

    @Test func frameOnAMissingScreenMovesToTheFallback() {
        let frame = CGRect(x: 5000, y: 100, width: 240, height: 220)
        let fitted = ScreenPlacement.fitted(frame, visibleFrames: [main], fallback: main)
        #expect(main.contains(fitted))
        #expect(fitted.size == frame.size)
    }

    @Test func frameAcrossTwoScreensGoesToTheOneItOverlapsMost() {
        let frame = CGRect(x: 1400, y: 100, width: 240, height: 220)
        let fitted = ScreenPlacement.fitted(frame, visibleFrames: [main, right], fallback: main)
        #expect(right.contains(fitted))
        #expect(fitted.minX == right.minX)
    }

    @Test func oversizedFrameShrinksToTheScreen() {
        let frame = CGRect(x: -50, y: -50, width: 3000, height: 2000)
        #expect(ScreenPlacement.fitted(frame, visibleFrames: [main], fallback: main) == main)
    }

    @Test func firstNoteIsCentered() {
        let frame = ScreenPlacement.newNoteFrame(after: nil, visibleFrame: main, existing: [])
        #expect(frame.midX == main.midX)
        #expect(frame.midY == main.midY)
        #expect(frame.size == ScreenPlacement.defaultNoteSize)
    }

    @Test func newNoteCascadesFromTheNoteInFront() {
        let reference = CGRect(x: 100, y: 400, width: 300, height: 300)
        let frame = ScreenPlacement.newNoteFrame(after: reference, visibleFrame: main, existing: [reference])
        #expect(frame.minX == 124)
        #expect(frame.maxY == reference.maxY - 24)
    }

    @Test func newNoteSkipsOccupiedSpots() {
        let size = ScreenPlacement.defaultNoteSize
        let centered = CGRect(
            x: main.midX - size.width / 2, y: main.midY - size.height / 2,
            width: size.width, height: size.height
        )
        let frame = ScreenPlacement.newNoteFrame(after: nil, visibleFrame: main, existing: [centered])
        #expect(frame.minX == centered.minX + 24)
        #expect(frame.maxY == centered.maxY - 24)
    }

    @Test func cascadeRestartsAtTheTopLeftWhenItRunsOffTheScreen() {
        let size = ScreenPlacement.defaultNoteSize
        let corner = CGRect(x: main.maxX - size.width, y: main.minY, width: size.width, height: size.height)
        let frame = ScreenPlacement.newNoteFrame(after: corner, visibleFrame: main, existing: [corner, corner.offsetBy(dx: 0, dy: 24)])
        #expect(main.contains(frame))
    }

    @Test func fullScreenOfNotesStillReturnsAFrame() {
        var existing: [CGRect] = []
        for column in 0..<60 {
            for row in 0..<40 {
                existing.append(CGRect(x: CGFloat(column) * 24, y: CGFloat(row) * 24, width: 240, height: 220))
            }
        }
        let frame = ScreenPlacement.newNoteFrame(after: nil, visibleFrame: main, existing: existing)
        #expect(main.contains(frame))
    }

    // MARK: Bubble dock

    let d: CGFloat = 52
    let m = ScreenPlacement.bubbleMargin
    let gap = ScreenPlacement.bubbleSpacing

    @Test func bubblesLineUpDownFromTheTopRightCorner() {
        let frames = ScreenPlacement.bubbleDock(count: 3, diameter: d, corner: .topRight, in: main)
        #expect(frames == [
            CGRect(x: main.maxX - m - d, y: main.maxY - m - d, width: d, height: d),
            CGRect(x: main.maxX - m - d, y: main.maxY - m - 2 * d - gap, width: d, height: d),
            CGRect(x: main.maxX - m - d, y: main.maxY - m - 3 * d - 2 * gap, width: d, height: d),
        ])
    }

    @Test func bubblesLineUpUpFromTheBottomLeftCorner() {
        let frames = ScreenPlacement.bubbleDock(count: 2, diameter: d, corner: .bottomLeft, in: main)
        #expect(frames == [
            CGRect(x: main.minX + m, y: main.minY + m, width: d, height: d),
            CGRect(x: main.minX + m, y: main.minY + m + d + gap, width: d, height: d),
        ])
    }

    @Test(arguments: BubbleCorner.allCases)
    func everyBubbleStaysOnScreenWithoutOverlapping(corner: BubbleCorner) {
        let frames = ScreenPlacement.bubbleDock(count: 40, diameter: d, corner: corner, in: main)
        #expect(frames.count == 40)
        for (index, frame) in frames.enumerated() {
            #expect(main.contains(frame))
            for other in frames[(index + 1)...] {
                #expect(!frame.intersects(other))
            }
        }
    }

    @Test func aFullColumnContinuesBesideItTowardTheMiddle() {
        let short = CGRect(x: 0, y: 0, width: 800, height: 2 * m + 3 * d + 2 * gap) // room for 3
        let frames = ScreenPlacement.bubbleDock(count: 4, diameter: d, corner: .topRight, in: short)
        #expect(frames[3].minX == frames[0].minX - d - gap)
        #expect(frames[3].minY == frames[0].minY)
    }

    @Test func noBubblesNoFrames() {
        #expect(ScreenPlacement.bubbleDock(count: 0, diameter: d, corner: .topLeft, in: main).isEmpty)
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
