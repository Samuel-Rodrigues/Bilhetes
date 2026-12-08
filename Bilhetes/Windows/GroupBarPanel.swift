import AppKit

/// Small bar at the start of the bubble column, for the whole group: red closes every card,
/// yellow minimizes the group into one bubble, the pin keeps the whole app on top. Dragging
/// it moves the group like dragging a bubble. While the group is minimized, the panel is
/// that one bubble (with the number of notes); clicking it brings everything back.
final class GroupBarPanel: NSPanel {
    let barView = GroupBarView()

    init() {
        super.init(
            contentRect: CGRect(origin: .zero, size: ScreenPlacement.groupBarSize),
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
        contentView = barView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Puts the bar (or the minimized bubble) at `frame` and shows it.
    func place(at frame: CGRect, minimized: Bool, noteCount: Int, keepOnTop: Bool, animated: Bool) {
        barView.isMinimized = minimized
        barView.noteCount = noteCount
        barView.keepOnTop = keepOnTop
        level = keepOnTop ? .floating : .normal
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

/// Draws the bar's buttons (or the minimized bubble) and turns clicks and drags into actions.
final class GroupBarView: NSView, NSViewToolTipOwner {
    var onCloseAll: () -> Void = {}
    var onMinimize: () -> Void = {}
    var onRestore: () -> Void = {}
    var onToggleKeepOnTop: () -> Void = {}
    var onDragBegan: () -> Void = {}
    var onDragged: (CGVector) -> Void = { _ in }
    var onDragEnded: (CGVector) -> Void = { _ in }
    var makeMenu: () -> NSMenu? = { nil }

    var isMinimized = false {
        didSet { if isMinimized != oldValue { refresh() } }
    }
    var noteCount = 0 {
        didSet { if noteCount != oldValue { refresh() } }
    }
    var keepOnTop = false {
        didSet { if keepOnTop != oldValue { refresh() } }
    }

    private enum Control {
        case close, minimize, pin
    }

    private static let dot: CGFloat = 12
    private static let red = NSColor(srgbRed: 1, green: 0.373, blue: 0.341, alpha: 1)
    private static let yellow = NSColor(srgbRed: 0.996, green: 0.737, blue: 0.180, alpha: 1)

    private var isHovering = false
    private var pressed: (location: CGPoint, control: Control?)?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func refresh() {
        needsDisplay = true
        needsLayout = true
        toolTip = isMinimized
            ? "Bilhetes: \(noteCount) \(noteCount == 1 ? "nota" : "notas"). Clique para mostrar."
            : nil
        setAccessibilityLabel(isMinimized ? "Bilhetes minimizado, \(noteCount) notas" : "Controles do Bilhetes")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    // MARK: Layout of the controls

    private func rect(for control: Control) -> CGRect {
        let d = Self.dot
        let y = bounds.midY - d / 2
        let start: CGFloat = 9
        let spacing: CGFloat = 8
        let index: CGFloat = switch control {
        case .close: 0
        case .minimize: 1
        case .pin: 2
        }
        return CGRect(x: start + index * (d + spacing), y: y, width: d, height: d)
    }

    private func control(at point: CGPoint) -> Control? {
        guard !isMinimized else { return nil }
        return [Control.close, .minimize, .pin].first { rect(for: $0).insetBy(dx: -3, dy: -4).contains(point) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius - 0.5, yRadius: radius - 0.5)
        NSColor.windowBackgroundColor.withAlphaComponent(0.95).setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.lineWidth = 1
        shape.stroke()

        if isMinimized {
            drawCount()
            return
        }
        drawDot(.close, color: Self.red, glyph: "xmark")
        drawDot(.minimize, color: Self.yellow, glyph: "minus")
        drawPin()
    }

    private func drawDot(_ control: Control, color: NSColor, glyph: String) {
        let frame = rect(for: control)
        let dot = NSBezierPath(ovalIn: frame)
        color.setFill()
        dot.fill()
        NSColor.black.withAlphaComponent(0.12).setStroke()
        dot.lineWidth = 0.5
        dot.stroke()
        guard isHovering else { return }
        drawSymbol(glyph, in: frame.insetBy(dx: 2.5, dy: 2.5), pointSize: 7, weight: .bold, color: NSColor.black.withAlphaComponent(0.55))
    }

    private func drawPin() {
        let frame = rect(for: .pin).insetBy(dx: -1, dy: -1)
        let color: NSColor = keepOnTop ? .controlAccentColor : .secondaryLabelColor
        drawSymbol(keepOnTop ? "pin.fill" : "pin", in: frame, pointSize: 11, weight: .medium, color: color)
    }

    private func drawCount() {
        let text = NSAttributedString(string: "\(noteCount)", attributes: [
            .font: NSFont.systemFont(ofSize: round(bounds.height * 0.36), weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ])
        let size = text.size()
        text.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }

    private func drawSymbol(_ name: String, in frame: CGRect, pointSize: CGFloat, weight: NSFont.Weight, color: NSColor) {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = image.size
        image.draw(in: CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
    }

    // MARK: Hover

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
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        pressed = (NSEvent.mouseLocation, control(at: convert(event.locationInWindow, from: nil)))
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressed else { return }
        let now = NSEvent.mouseLocation
        if !isDragging {
            guard BubbleView.isDrag(from: pressed.location, to: now) else { return }
            isDragging = true
            onDragBegan()
        }
        onDragged(CGVector(dx: now.x - pressed.location.x, dy: now.y - pressed.location.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = nil
            isDragging = false
        }
        guard let pressed else { return }
        if isDragging {
            let now = NSEvent.mouseLocation
            onDragEnded(CGVector(dx: now.x - pressed.location.x, dy: now.y - pressed.location.y))
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        if isMinimized {
            if bounds.contains(point) { onRestore() }
            return
        }
        // A button acts only if the press started and ended on it.
        guard let control = pressed.control, control == self.control(at: point) else { return }
        switch control {
        case .close: onCloseAll()
        case .minimize: onMinimize()
        case .pin: onToggleKeepOnTop()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        makeMenu()
    }

    // Tooltips for the buttons.
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        switch control(at: point) {
        case .close: "Fechar todos os cards"
        case .minimize: "Minimizar o Bilhetes"
        case .pin: keepOnTop ? "Deixar de manter por cima" : "Manter o Bilhetes por cima de tudo"
        case nil: ""
        }
    }

    override func layout() {
        super.layout()
        removeAllToolTips()
        if !isMinimized {
            for control in [Control.close, .minimize, .pin] {
                addToolTip(rect(for: control).insetBy(dx: -3, dy: -4), owner: self, userData: nil)
            }
        }
    }
}
