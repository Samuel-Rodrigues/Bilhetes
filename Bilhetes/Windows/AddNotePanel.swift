import AppKit

/// The "+" after the last bubble: a neutral glass circle the size of a bubble. Clicking it
/// creates a note; dragging it moves the whole group, like a bubble or the group bar.
final class AddNotePanel: NSPanel {
    let addView = AddNoteView()

    init() {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 52, height: 52),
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
        isMovable = false
        contentView = addView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(at frame: CGRect, style: BubbleStyle, keepOnTop: Bool, animated: Bool) {
        addView.style = style
        level = .floating // Like the cards (`NoteWindowController.applyLevel`).
        collectionBehavior = keepOnTop
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            : [.managed, .fullScreenNone, .ignoresCycle]
        if animated, isVisible, frame != self.frame {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = BubblePanel.moveDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                animator().setFrame(frame, display: true)
            }, completionHandler: { [weak self] in
                Task { @MainActor in self?.invalidateShadow() }
            })
        } else {
            setFrame(frame, display: true)
            invalidateShadow()
        }
        if !isVisible {
            orderFrontRegardless() // See `BubblePanel.show`: a plain orderFront can be dropped.
        }
    }
}

final class AddNoteView: NSView {
    var onClick: () -> Void = {}
    var onDragBegan: () -> Void = {}
    var onDragged: (CGVector) -> Void = { _ in }
    var onDragEnded: (CGVector) -> Void = { _ in }
    var makeMenu: () -> NSMenu? = { nil }

    /// A round glass "+" with bubbles; with mini cards a "+ Nova nota" capsule of the group
    /// bar's glass, lower than a mini card and in gray (decision of 08/12/2026: readable on
    /// any wallpaper, and quieter than the notes; a dashed outline without glass vanished on
    /// dark desktops).
    var style: BubbleStyle = .bubbles {
        didSet {
            guard style != oldValue else { return }
            needsLayout = true
            face.needsDisplay = true
        }
    }

    private let face = GlassFaceView()
    private lazy var glass = Glass.host(face, cornerRadius: 20)
    private var isHovering = false
    private var pressLocation: CGPoint?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(glass)
        face.drawer = { [weak self] rect in self?.drawContent(in: rect) }
        toolTip = "Nova nota (⌘N)"
        setAccessibilityLabel("Nova nota")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        // Same glass size as a bubble's (which leaves room for its "open" ring).
        glass.frame = bounds.insetBy(dx: BubbleView.ringGap, dy: BubbleView.ringGap)
        Glass.setCornerRadius(glass.frame.height / 2, of: glass) // A circle or a capsule.
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        face.needsDisplay = true
    }

    private func drawContent(in bounds: CGRect) {
        let radius = bounds.height / 2
        Glass.fillLightBase(NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius))
        if style == .miniCards {
            drawCapsuleLabel(in: bounds)
            return
        }
        if isHovering {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(ovalIn: bounds).fill()
        }
        let side = round(bounds.height * 0.4)
        let color: NSColor = isHovering ? .labelColor : .secondaryLabelColor
        let configuration = NSImage.SymbolConfiguration(pointSize: side, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let plus = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = plus.size
        plus.draw(in: CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height))
    }

    /// "+ Nova nota" in gray on the capsule (darker on hover, with a light wash).
    private func drawCapsuleLabel(in bounds: CGRect) {
        if isHovering {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        }
        let color: NSColor = isHovering ? .labelColor : .secondaryLabelColor
        let title = NSAttributedString(string: "Nova nota", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: color,
        ])
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let plus = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
        let plusSize = plus?.size ?? .zero
        let titleSize = title.size()
        let total = plusSize.width + 5 + titleSize.width
        var x = (bounds.midX - total / 2).rounded()
        plus?.draw(in: CGRect(x: x, y: (bounds.midY - plusSize.height / 2).rounded(), width: plusSize.width, height: plusSize.height))
        x += plusSize.width + 5
        title.draw(at: CGPoint(x: x, y: (bounds.midY - titleSize.height / 2).rounded()))
    }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        face.needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        face.needsDisplay = true
    }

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
            onDragBegan()
        }
        onDragged(CGVector(dx: now.x - start.x, dy: now.y - start.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressLocation = nil
            isDragging = false
        }
        guard let start = pressLocation else { return }
        if isDragging {
            let now = NSEvent.mouseLocation
            onDragEnded(CGVector(dx: now.x - start.x, dy: now.y - start.y))
        } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        makeMenu()
    }
}
