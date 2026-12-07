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

    // MARK: Bubble

    let d = ScreenPlacement.bubbleDiameter

    @Test func bubbleGoesToTheNoteCornerOnTheNoteSideOfTheScreen() {
        let topLeft = CGRect(x: 100, y: 500, width: 240, height: 220)
        #expect(ScreenPlacement.bubbleFrame(forNote: topLeft, in: main) == CGRect(x: 100, y: 720 - d, width: d, height: d))

        let bottomRight = CGRect(x: 1000, y: 100, width: 240, height: 220)
        #expect(ScreenPlacement.bubbleFrame(forNote: bottomRight, in: main) == CGRect(x: 1240 - d, y: 100, width: d, height: d))
    }

    @Test(arguments: [
        CGRect(x: 100, y: 500, width: 240, height: 220),
        CGRect(x: 1000, y: 500, width: 300, height: 200),
        CGRect(x: 100, y: 50, width: 240, height: 400),
        CGRect(x: 1100, y: 40, width: 260, height: 220),
    ])
    func collapsingAndExpandingInPlaceRestoresTheNote(note: CGRect) {
        let bubble = ScreenPlacement.bubbleFrame(forNote: note, in: main)
        #expect(ScreenPlacement.expandedFrame(noteSize: note.size, bubble: bubble, in: main) == note)
    }

    @Test func noteExpandsTowardTheMiddleOfTheScreen() {
        let size = CGSize(width: 240, height: 220)
        let nearTopRight = CGRect(x: main.maxX - d - 5, y: main.maxY - d - 5, width: d, height: d)
        let frame = ScreenPlacement.expandedFrame(noteSize: size, bubble: nearTopRight, in: main)
        #expect(frame.maxX == nearTopRight.maxX)
        #expect(frame.maxY == nearTopRight.maxY)
        #expect(main.contains(frame))
    }

    @Test func expandedNoteStaysOnScreenWhenItIsTallerThanTheRoomLeft() {
        let size = CGSize(width: 240, height: 600)
        let lowLeft = CGRect(x: 10, y: 300, width: d, height: d) // lower half: grows upward
        let frame = ScreenPlacement.expandedFrame(noteSize: size, bubble: lowLeft, in: main)
        #expect(main.contains(frame))
        #expect(frame.size == size)
    }

    @Test func bubbleOfANoteHalfOffScreenStaysOnScreen() {
        let note = CGRect(x: -200, y: 700, width: 240, height: 220)
        #expect(main.contains(ScreenPlacement.bubbleFrame(forNote: note, in: main)))
    }

    @Test func bubbleOnTheSecondScreenUsesThatScreen() {
        let bubble = CGRect(x: 3000, y: 900, width: d, height: d)
        #expect(ScreenPlacement.screen(for: bubble, visibleFrames: [main, right], fallback: main) == right)
    }

    @Test func smallMovesAreClicksAndLargerOnesAreDrags() {
        let start = CGPoint(x: 100, y: 100)
        #expect(!BubbleView.isDrag(from: start, to: CGPoint(x: 102, y: 102)))
        #expect(BubbleView.isDrag(from: start, to: CGPoint(x: 104, y: 100)))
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
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 10) == ScreenPlacement.bubblePillMinWidth)
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 900) == ScreenPlacement.bubblePillMaxWidth)
        #expect(ScreenPlacement.bubblePillWidth(textWidth: 150) == d + 150 + 16)
    }
}
