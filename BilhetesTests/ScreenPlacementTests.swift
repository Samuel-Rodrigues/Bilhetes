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
}
