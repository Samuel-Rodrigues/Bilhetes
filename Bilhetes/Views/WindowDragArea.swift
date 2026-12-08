import AppKit
import SwiftUI

/// What dragging a card's top strip does: move the whole group (cards cannot move alone;
/// see `NoteDock`). The deltas are how far the pointer went since the drag began.
struct GroupDragActions {
    var began: () -> Void = {}
    var moved: (CGVector) -> Void = { _ in }
    var ended: (CGVector) -> Void = { _ in }
}

/// The draggable part of a card's top strip. SwiftUI content does not reliably let mouse
/// downs through to the title bar, so this view handles the drag itself.
struct WindowDragArea: NSViewRepresentable {
    var drag: GroupDragActions

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.drag = drag
        return view
    }

    func updateNSView(_ nsView: DragView, context: Context) {
        nsView.drag = drag
    }

    final class DragView: NSView {
        var drag = GroupDragActions()
        private var pressLocation: CGPoint?
        private var isDragging = false

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            pressLocation = NSEvent.mouseLocation
            isDragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = pressLocation else { return }
            let now = NSEvent.mouseLocation
            if !isDragging {
                guard BubbleView.isDrag(from: start, to: now) else { return }
                isDragging = true
                drag.began()
            }
            drag.moved(CGVector(dx: now.x - start.x, dy: now.y - start.y))
        }

        override func mouseUp(with event: NSEvent) {
            defer {
                pressLocation = nil
                isDragging = false
            }
            guard let start = pressLocation, isDragging else { return }
            let now = NSEvent.mouseLocation
            drag.ended(CGVector(dx: now.x - start.x, dy: now.y - start.y))
        }
    }
}
