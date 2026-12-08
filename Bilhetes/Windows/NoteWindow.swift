import AppKit

/// Frameless-looking note card: a titled window with a transparent, hidden title bar, so it
/// keeps native resizing, rounded corners, shadow and window cycling (⌘`). Cards are placed
/// by `NoteDock`: they cannot be moved, but they can be resized.
///
/// It is a non-activating panel: macOS shows only those over another app's full-screen
/// Space, which "Manter Bilhetes por Cima" needs (a plain window stayed behind). Clicking a
/// card still activates the app (see `becomeKey`), so the menus and shortcuts are Bilhetes'.
final class NoteWindow: NSPanel {

    init(frame: CGRect) {
        super.init(
            contentRect: frame,
            styleMask: [.titled, .resizable, .fullSizeContentView, .nonactivatingPanel],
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
        hidesOnDeactivate = false
        isFloatingPanel = false
        becomesKeyOnlyIfNeeded = false
        isRestorable = false
        tabbingMode = .disallowed
        collectionBehavior = [.fullScreenNone]
        minSize = ScreenPlacement.cardMinSize
        maxSize = NSSize(width: ScreenPlacement.cardMaxWidth, height: .greatestFiniteMagnitude)
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Typing in a card makes Bilhetes the active app, as with a normal window.
    override func becomeKey() {
        super.becomeKey()
        if !NSApp.isActive {
            NSApp.activate()
        }
    }
}
