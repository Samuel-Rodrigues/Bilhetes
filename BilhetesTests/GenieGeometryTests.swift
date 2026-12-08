import CoreGraphics
import Testing
@testable import Bilhetes

struct GenieGeometryTests {
    let card = CGRect(x: 100, y: 100, width: 240, height: 300)
    let bubble = CGRect(x: 20, y: 340, width: 60, height: 60)
    let count = 10

    func slices(_ progress: Double, bubble: CGRect? = nil) -> [CGRect] {
        (0..<count).map {
            GenieGeometry.sliceFrame(index: $0, count: count, card: card, bubble: bubble ?? self.bubble, progress: progress)
        }
    }

    @Test func atTheStartTheSlicesMakeTheCard() {
        let frames = slices(0)
        #expect(abs(frames[0].minX - card.minX) < 0.01)
        #expect(abs(frames[count - 1].maxX - card.maxX) < 1)
        #expect(frames.allSatisfy { abs($0.height - card.height) < 0.01 && abs($0.midY - card.midY) < 0.01 })
    }

    @Test func atTheEndEverySliceIsInTheBubble() {
        for frame in slices(1) {
            #expect(frame.minX >= bubble.minX - 0.01 && frame.maxX <= bubble.maxX + 1)
            #expect(abs(frame.midY - bubble.midY) < 0.01)
            #expect(frame.height <= bubble.height)
        }
    }

    @Test func theSideNearestTheBubbleLeads() {
        let middle = slices(0.4)
        // Bubble on the left: the leftmost slice is already narrower than the rightmost.
        #expect(middle[0].height < middle[count - 1].height)
        let rightBubble = CGRect(x: 360, y: 340, width: 60, height: 60)
        let mirrored = slices(0.4, bubble: rightBubble)
        #expect(mirrored[count - 1].height < mirrored[0].height)
    }

    @Test func fadesOnlyAtTheBubbleEnd() {
        #expect(GenieGeometry.opacity(progress: 0) == 1)
        #expect(GenieGeometry.opacity(progress: 0.7) == 1)
        #expect(GenieGeometry.opacity(progress: 1) == 0)
    }
}
