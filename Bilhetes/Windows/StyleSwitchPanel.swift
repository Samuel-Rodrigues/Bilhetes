import AppKit

/// The small switch under the "+": a glass capsule with a circle (bubbles) and a rectangle
/// (mini cards); the current style is highlighted and a click picks the other. Dragging it
/// moves the whole group, like the rest of the column.
final class StyleSwitchPanel: NSPanel {
    static let height: CGFloat = 28

    let switchView = StyleSwitchView()

    init() {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 52, height: Self.height),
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
        contentView = switchView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func place(at frame: CGRect, style: BubbleStyle, keepOnTop: Bool, animated: Bool) {
        switchView.style = style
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

final class StyleSwitchView: NSView, NSViewToolTipOwner {
    var onChoose: (BubbleStyle) -> Void = { _ in }
    var onDragBegan: () -> Void = {}
    var onDragged: (CGVector) -> Void = { _ in }
    var onDragEnded: (CGVector) -> Void = { _ in }
    var makeMenu: () -> NSMenu? = { nil }

    var style: BubbleStyle = .bubbles {
        didSet {
            guard style != oldValue else { return }
            face.needsDisplay = true
            setAccessibilityValue(style.title)
        }
    }

    private let face = GlassFaceView()
    private lazy var glass = Glass.host(face, cornerRadius: StyleSwitchPanel.height / 2)
    private var hovered: BubbleStyle?
    private var pressLocation: CGPoint?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(glass)
        face.drawer = { [weak self] rect in self?.drawContent(in: rect) }
        setAccessibilityLabel("Estilo da coluna")
        setAccessibilityValue(style.title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onChoose(style == .bubbles ? .miniCards : .bubbles)
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        glass.frame = bounds // Not autoresizing: the view starts out with a zero frame.
        Glass.setCornerRadius(bounds.height / 2, of: glass)
        removeAllToolTips()
        for option in BubbleStyle.allCases {
            addToolTip(rect(for: option), owner: self, userData: nil)
        }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    /// Left half: bubbles; right half: mini cards.
    private func rect(for option: BubbleStyle) -> CGRect {
        let half = bounds.width / 2
        return CGRect(x: option == .bubbles ? 0 : half, y: 0, width: half, height: bounds.height)
    }

    private func option(at point: CGPoint) -> BubbleStyle? {
        BubbleStyle.allCases.first { rect(for: $0).contains(point) }
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        option(at: point).map { $0 == .bubbles ? "Mostrar como bolinhas" : "Mostrar como mini cards" } ?? ""
    }

    // MARK: Drawing

    private func drawContent(in bounds: CGRect) {
        let capsule = NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        Glass.fillLightBase(capsule)
        for option in BubbleStyle.allCases {
            var segment = rect(for: option).insetBy(dx: 3, dy: 3)
            segment.size.height = bounds.height - 6
            let selected = option == style
            if selected || hovered == option {
                let fill = NSBezierPath(roundedRect: segment, xRadius: segment.height / 2, yRadius: segment.height / 2)
                (selected ? NSColor.controlAccentColor.withAlphaComponent(0.18) : NSColor.labelColor.withAlphaComponent(0.07)).setFill()
                fill.fill()
            }
            drawSymbol(
                option == .bubbles ? "circle.fill" : "rectangle.fill",
                in: segment,
                color: selected ? .controlAccentColor : .secondaryLabelColor
            )
        }
    }

    private func drawSymbol(_ name: String, in frame: CGRect, color: NSColor) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = image.size
        image.draw(in: CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
    }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let option = option(at: convert(event.locationInWindow, from: nil))
        guard option != hovered else { return }
        hovered = option
        face.needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = nil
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
        } else if let option = option(at: convert(event.locationInWindow, from: nil)), option != style {
            onChoose(option)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        makeMenu()
    }
}
