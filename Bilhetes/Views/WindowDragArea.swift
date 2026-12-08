import AppKit
import SwiftUI

/// Area that moves its window when dragged, if the window can move (note cards cannot:
/// `NoteDock` places them). SwiftUI content does not reliably let mouse downs through to
/// the title bar, so the header drags the window explicitly.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView {
        DragView()
    }

    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { window?.isMovable ?? false }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window, window.isMovable else { return }
            window.performDrag(with: event)
        }
    }
}
