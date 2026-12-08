import AppKit

/// Frameless-looking note card: a titled window with a transparent, hidden title bar, so it
/// keeps native resizing, rounded corners, shadow and window cycling (⌘`). Cards are placed
/// by `NoteDock`: they cannot be moved, and only their height can be changed.
final class NoteWindow: NSWindow {

    init(frame: CGRect) {
        super.init(
            contentRect: frame,
            styleMask: [.titled, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        collectionBehavior = [.fullScreenNone]
        minSize = NSSize(width: ScreenPlacement.cardWidth, height: ScreenPlacement.cardMinHeight)
        maxSize = NSSize(width: ScreenPlacement.cardWidth, height: .greatestFiniteMagnitude)
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
