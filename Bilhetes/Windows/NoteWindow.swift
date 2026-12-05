import AppKit

/// Frameless-looking note window: a titled window with a transparent, hidden title bar,
/// so it keeps native resizing, rounded corners, shadow and window cycling (⌘`).
final class NoteWindow: NSWindow {
    static let minimumSize = NSSize(width: 160, height: 120)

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
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        isRestorable = false
        tabbingMode = .disallowed
        collectionBehavior = [.fullScreenNone]
        minSize = Self.minimumSize
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
