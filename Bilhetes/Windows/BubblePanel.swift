import AppKit

/// Round, borderless panel showing a collapsed note. It never becomes key and does not
/// activate the app, so dragging bubbles around does not steal focus from other apps.
final class BubblePanel: NSPanel {
    let bubbleView = BubbleView()

    init() {
        let size = ScreenPlacement.bubbleDiameter
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isRestorable = false
        isExcludedFromWindowsMenu = true
        isMovable = false // BubbleView moves it, so it can tell a click from a drag.
        contentView = bubbleView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(note: NoteModel, frame: CGRect) {
        bubbleView.update(note: note)
        setFrame(frame, display: true)
        orderFront(nil)
        invalidateShadow()
    }
}

/// Colored circle with the note's initial. A click expands the note; a drag past
/// `dragThreshold` moves the bubble instead.
final class BubbleView: NSView {
    nonisolated static let dragThreshold: CGFloat = 3

    var onClick: () -> Void = {}
    var onMoved: (CGRect) -> Void = { _ in }

    private var color: NoteColor = .yellow
    private var initial = ""
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var isDragging = false

    nonisolated static func isDrag(from start: CGPoint, to current: CGPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) > dragThreshold
    }

    func update(note: NoteModel) {
        color = note.color
        initial = note.initial
        toolTip = note.title
        setAccessibilityLabel("Nota recolhida: \(note.title)")
        needsDisplay = true
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
        color.background.setFill()
        circle.fill()
        NSColor.separatorColor.setStroke()
        circle.lineWidth = 1
        circle.stroke()

        guard !initial.isEmpty else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        let text = NSAttributedString(string: initial, attributes: attributes)
        let size = text.size()
        text.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        dragStart = (NSEvent.mouseLocation, window.frame.origin)
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, let dragStart else { return }
        let mouse = NSEvent.mouseLocation
        if !isDragging {
            isDragging = Self.isDrag(from: dragStart.mouse, to: mouse)
        }
        guard isDragging else { return }
        window.setFrameOrigin(CGPoint(
            x: dragStart.origin.x + mouse.x - dragStart.mouse.x,
            y: dragStart.origin.y + mouse.y - dragStart.mouse.y
        ))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragStart = nil
            isDragging = false
        }
        guard dragStart != nil else { return }
        if isDragging, let window {
            onMoved(window.frame)
        } else {
            onClick()
        }
    }
}
