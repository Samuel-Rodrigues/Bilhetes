import AppKit

/// Round, borderless panel showing a collapsed note. It never becomes key and does not
/// activate the app, so dragging bubbles around does not steal focus from other apps.
///
/// While the pointer rests on it, it grows sideways (toward the middle of the screen) into
/// a pill with the note's title and a summary; the circle part stays where it was.
final class BubblePanel: NSPanel {
    let bubbleView = BubbleView()

    /// Width of the pill, set when the note is shown.
    private var expandedWidth = ScreenPlacement.bubbleDiameter
    private(set) var isExpanded = false
    private var extendsLeft = false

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
        bubbleView.onHover = { [weak self] inside in
            self?.setExpanded(inside, animated: true)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Frame of the circle, also while expanded (where the note opens from and what is saved).
    var circleFrame: CGRect {
        ScreenPlacement.bubbleCircle(inPill: frame, extendsLeft: extendsLeft && isExpanded)
    }

    func show(note: NoteModel, frame: CGRect, inFront: Bool = false) {
        bubbleView.update(note: note)
        expandedWidth = bubbleView.expandedWidth
        isExpanded = false
        bubbleView.extendsLeft = false
        setFrame(frame, display: true)
        if inFront {
            orderFrontRegardless()
        } else {
            orderFront(nil)
        }
        invalidateShadow()
        #if DEBUG
        // `-debugExpandBubbles YES` shows every bubble expanded, to check the drawing.
        if UserDefaults.standard.bool(forKey: "debugExpandBubbles") {
            setExpanded(true, animated: false)
        }
        #endif
    }

    func setExpanded(_ expanded: Bool, animated: Bool) {
        guard expanded != isExpanded, isVisible else { return }
        let circle = circleFrame
        let target: CGRect
        if expanded {
            let placement = ScreenPlacement.bubblePill(
                circle: circle,
                width: expandedWidth,
                in: Screens.visibleFrame(for: circle)
            )
            extendsLeft = placement.extendsLeft
            bubbleView.extendsLeft = placement.extendsLeft
            target = placement.frame
        } else {
            target = circle
        }
        isExpanded = expanded
        guard animated else {
            setFrame(target, display: true)
            invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor in self?.invalidateShadow() }
        })
    }
}

/// Colored circle with the note's initial; a pill with title and summary while hovered.
/// A click expands the note; a drag past `dragThreshold` moves the bubble instead.
final class BubbleView: NSView {
    nonisolated static let dragThreshold: CGFloat = 3
    private static let hoverDelay: Duration = .milliseconds(150)

    var onClick: () -> Void = {}
    /// Circle frame after a drag.
    var onMoved: (CGRect) -> Void = { _ in }
    /// Pointer entered (`true`) or left (`false`), after a short delay for entering.
    var onHover: (Bool) -> Void = { _ in }
    /// Which side the pill grows to (the circle stays on the other end).
    var extendsLeft = false {
        didSet { needsDisplay = true }
    }

    private var color: NoteColor = .yellow
    private var initial = ""
    private var title = ""
    private var summary = ""
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var isDragging = false
    private var hoverTask: Task<Void, Never>?
    private var trackingArea: NSTrackingArea?

    nonisolated static func isDrag(from start: CGPoint, to current: CGPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) > dragThreshold
    }

    func update(note: NoteModel) {
        color = note.color
        initial = note.initial
        title = note.title
        summary = note.summary
        setAccessibilityLabel(summary.isEmpty ? "Nota recolhida: \(title)" : "Nota recolhida: \(title). \(summary)")
        needsDisplay = true
    }

    /// Pill width that fits the title and summary (within limits).
    var expandedWidth: CGFloat {
        let textWidth = max(
            (title as NSString).size(withAttributes: [.font: Self.titleFont]).width,
            (summary as NSString).size(withAttributes: [.font: Self.summaryFont]).width
        )
        return ScreenPlacement.bubblePillWidth(textWidth: textWidth)
    }

    private static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    private static let summaryFont = NSFont.systemFont(ofSize: 11)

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

    // MARK: Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard !isDragging else { return }
        hoverTask?.cancel()
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: Self.hoverDelay)
            guard !Task.isCancelled else { return }
            self?.onHover(true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        hoverTask?.cancel()
        hoverTask = nil
        guard !isDragging else { return }
        onHover(false)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let diameter = bounds.height
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1),
            xRadius: diameter / 2 - 1,
            yRadius: diameter / 2 - 1
        )
        color.background.setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.lineWidth = 1
        shape.stroke()

        let circle = extendsLeft
            ? CGRect(x: bounds.maxX - diameter, y: 0, width: diameter, height: diameter)
            : CGRect(x: 0, y: 0, width: diameter, height: diameter)
        if !initial.isEmpty {
            let text = NSAttributedString(string: initial, attributes: [
                .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
                .foregroundColor: NSColor.labelColor,
            ])
            let size = text.size()
            text.draw(at: CGPoint(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2))
        }

        // Title and summary, only once there is room for them (also during the animation).
        let textRect = extendsLeft
            ? CGRect(x: 14, y: 0, width: bounds.width - diameter - 14, height: diameter)
            : CGRect(x: diameter, y: 0, width: bounds.width - diameter - 14, height: diameter)
        guard textRect.width > 24 else { return }
        drawText(in: textRect)
    }

    private func drawText(in rect: CGRect) {
        let truncating = NSMutableParagraphStyle()
        truncating.lineBreakMode = .byTruncatingTail
        let titleText = NSAttributedString(string: title, attributes: [
            .font: Self.titleFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: truncating,
        ])
        let summaryText = NSAttributedString(string: summary, attributes: [
            .font: Self.summaryFont, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: truncating,
        ])
        let titleHeight = ceil(Self.titleFont.ascender - Self.titleFont.descender)
        let summaryHeight = ceil(Self.summaryFont.ascender - Self.summaryFont.descender)
        if summary.isEmpty {
            titleText.draw(in: CGRect(x: rect.minX, y: rect.midY - titleHeight / 2, width: rect.width, height: titleHeight))
        } else {
            let total = titleHeight + summaryHeight + 1
            let top = rect.midY + total / 2
            titleText.draw(in: CGRect(x: rect.minX, y: top - titleHeight, width: rect.width, height: titleHeight))
            summaryText.draw(in: CGRect(x: rect.minX, y: top - total, width: rect.width, height: summaryHeight))
        }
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
            hoverTask?.cancel()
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
        if isDragging, let panel = window as? BubblePanel {
            // Drop back to a circle where the circle part of the pill was.
            let circle = panel.circleFrame
            panel.setExpanded(false, animated: false)
            panel.setFrame(circle, display: true)
            onMoved(circle)
        } else {
            onClick()
        }
    }
}
