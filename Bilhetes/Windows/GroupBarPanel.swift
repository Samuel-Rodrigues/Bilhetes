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
    func place(at frame: CGRect, minimized: Bool, noteCount: Int, keepOnTop: Bool, groupTitle: String, style: BubbleStyle, animated: Bool) {
        barView.groupTitle = groupTitle
        barView.style = style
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

/// The bar's glass with its buttons (or the minimized bubble), and the clicks and drags.
final class GroupBarView: NSView, NSViewToolTipOwner {
    private let face = GlassFaceView()
    private lazy var glass = Glass.host(face, cornerRadius: ScreenPlacement.groupBarSize.height / 2)

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(glass)
        face.drawer = { [weak self] rect in self?.drawContent(in: rect) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var onCloseAll: () -> Void = {}
    var onMinimize: () -> Void = {}
    var onRestore: () -> Void = {}
    var onToggleKeepOnTop: () -> Void = {}
    var onSearch: () -> Void = {}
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
    /// The group shown ("Todos" for every note): the title, which opens the group menu.
    var groupTitle = "Todos" {
        didSet { if groupTitle != oldValue { refresh() } }
    }
    /// The title was clicked: show the group menu below `rect` (view coordinates).
    var onGroupMenu: (_ rect: CGRect) -> Void = { _ in }
    /// Bubbles or mini cards: the view buttons show which one, like Finder's view buttons.
    var style: BubbleStyle = .bubbles {
        didSet { if style != oldValue { refresh() } }
    }
    var onChooseStyle: (BubbleStyle) -> Void = { _ in }

    private enum Control {
        case close, minimize, title, viewBubbles, viewMiniCards, search, pin
    }

    // The window buttons' size, spacing and colors, as in macOS title bars.
    private static let dot: CGFloat = 12
    private static let red = NSColor(srgbRed: 1, green: 0.373, blue: 0.341, alpha: 1)
    private static let yellow = NSColor(srgbRed: 0.996, green: 0.737, blue: 0.180, alpha: 1)
    private static let inset: CGFloat = 11

    private var isHovering = false
    private var hoveredControl: Control?
    private var pressed: (location: CGPoint, control: Control?)?
    private var isDragging = false
    private var trackingArea: NSTrackingArea?

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func refresh() {
        face.needsDisplay = true
        needsLayout = true
        toolTip = isMinimized
            ? "Bilhetes: \(noteCount) \(noteCount == 1 ? "nota" : "notas"). Clique para mostrar."
            : nil
        setAccessibilityLabel(isMinimized ? "Bilhetes minimizado, \(noteCount) notas" : "Controles do Bilhetes")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        face.needsDisplay = true
    }

    // MARK: Layout of the controls

    /// Red and yellow on the left, like a window's buttons; the pin at the right end.
    private func rect(for control: Control) -> CGRect {
        let d = Self.dot
        let y = (bounds.midY - d / 2).rounded()
        return switch control {
        case .close: CGRect(x: Self.inset, y: y, width: d, height: d)
        case .minimize: CGRect(x: Self.inset + d + 8, y: y, width: d, height: d)
        case .title: titleRect
        case .viewBubbles: CGRect(x: viewButtonsRect.minX + 2, y: viewButtonsRect.minY + 2, width: 22, height: viewButtonsRect.height - 4)
        case .viewMiniCards: CGRect(x: viewButtonsRect.midX, y: viewButtonsRect.minY + 2, width: 22, height: viewButtonsRect.height - 4)
        case .search: CGRect(x: bounds.maxX - Self.inset - 18 - 8 - 18, y: (bounds.midY - 9).rounded(), width: 18, height: 18)
        case .pin: CGRect(x: bounds.maxX - Self.inset - 18, y: (bounds.midY - 9).rounded(), width: 18, height: 18)
        }
    }

    private func control(at point: CGPoint) -> Control? {
        guard !isMinimized else { return nil }
        return [Control.close, .minimize, .viewBubbles, .viewMiniCards, .search, .pin, .title].first { rect(for: $0).insetBy(dx: -3, dy: -4).contains(point) }
    }

    // MARK: Drawing

    override func layout() {
        super.layout()
        glass.frame = bounds // Not autoresizing: the view starts out with a zero frame.
        Glass.setCornerRadius(bounds.height / 2, of: glass)
        removeAllToolTips()
        if !isMinimized {
            for control in [Control.close, .minimize, .title, .viewBubbles, .viewMiniCards, .search, .pin] {
                addToolTip(rect(for: control).insetBy(dx: -3, dy: -4), owner: self, userData: nil)
            }
        }
    }

    private func drawContent(in bounds: CGRect) {
        Glass.fillLightBase(NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2))
        if isMinimized {
            drawCount(in: bounds)
            return
        }
        drawDot(.close, color: Self.red, glyph: "xmark")
        drawDot(.minimize, color: Self.yellow, glyph: "minus")
        drawViewButtons()
        drawSearch()
        drawPin()
        drawTitle(in: bounds)
    }

    private func drawDot(_ control: Control, color: NSColor, glyph: String) {
        let frame = rect(for: control)
        let dot = NSBezierPath(ovalIn: frame)
        color.setFill()
        dot.fill()
        NSColor.black.withAlphaComponent(0.15).setStroke()
        dot.lineWidth = 0.5
        dot.stroke()
        guard isHovering else { return }
        drawSymbol(glyph, in: frame, pointSize: 7.5, weight: .bold, color: NSColor.black.withAlphaComponent(0.5))
    }

    private func drawViewButtons() {
        let capsule = viewButtonsRect
        NSColor.labelColor.withAlphaComponent(0.06).setFill()
        NSBezierPath(roundedRect: capsule, xRadius: capsule.height / 2, yRadius: capsule.height / 2).fill()
        for (control, option, symbol) in [(Control.viewBubbles, BubbleStyle.bubbles, "circle.grid.2x2"), (.viewMiniCards, .miniCards, "list.bullet")] {
            let frame = rect(for: control)
            let selected = style == option
            if selected || hoveredControl == control {
                (selected ? NSColor.white : NSColor.labelColor.withAlphaComponent(0.06)).setFill()
                let pill = NSBezierPath(roundedRect: frame, xRadius: frame.height / 2, yRadius: frame.height / 2)
                pill.fill()
                if selected {
                    NSColor.black.withAlphaComponent(0.08).setStroke()
                    pill.lineWidth = 0.5
                    pill.stroke()
                }
            }
            drawSymbol(symbol, in: frame, pointSize: 10, weight: .semibold, color: selected ? .labelColor : .secondaryLabelColor)
        }
    }

    private func drawSearch() {
        let frame = rect(for: .search)
        if hoveredControl == .search {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(ovalIn: frame.insetBy(dx: -2, dy: -2)).fill()
        }
        drawSymbol("magnifyingglass", in: frame, pointSize: 11, weight: .semibold, color: .secondaryLabelColor)
    }

    private func drawPin() {
        let frame = rect(for: .pin)
        if hoveredControl == .pin || keepOnTop {
            let highlight = NSBezierPath(ovalIn: frame.insetBy(dx: -2, dy: -2))
            (keepOnTop ? NSColor.controlAccentColor.withAlphaComponent(0.18) : NSColor.labelColor.withAlphaComponent(0.08)).setFill()
            highlight.fill()
        }
        let color: NSColor = keepOnTop ? .controlAccentColor : .secondaryLabelColor
        drawSymbol(keepOnTop ? "pin.fill" : "pin", in: frame, pointSize: 11, weight: .semibold, color: color)
    }

    /// The app's name in the middle, as in a title bar, when the bar is wide enough.
    private static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)

    /// The two view buttons (bubbles, mini cards), left of the search button, in a light
    /// capsule like Finder's view control.
    private var viewButtonsRect: CGRect {
        let searchMinX = bounds.maxX - Self.inset - 18 - 8 - 18
        return CGRect(x: searchMinX - 10 - 48, y: (bounds.midY - 11).rounded(), width: 48, height: 22)
    }

    /// Between the window buttons and the view buttons.
    private var titleSpace: CGRect {
        let minX = Self.inset + 2 * Self.dot + 8 + 10
        let maxX = viewButtonsRect.minX - 8
        return CGRect(x: minX, y: 0, width: max(maxX - minX, 0), height: bounds.height)
    }

    /// The group name with a ⌄, centered in `titleSpace` (cut with … if it does not fit).
    private var titleRect: CGRect {
        let space = titleSpace
        let textWidth = ceil((groupTitle as NSString).size(withAttributes: [.font: Self.titleFont]).width)
        let width = min(textWidth + 4 + 9 + 12, space.width)
        return CGRect(x: (space.midX - width / 2).rounded(), y: (bounds.midY - 10).rounded(), width: width, height: 20)
    }

    /// "Todos ⌄" / "Trabalho ⌄", as a pop-up button: a soft capsule shows on hover.
    private func drawTitle(in bounds: CGRect) {
        guard titleSpace.width > 40 else { return }
        let rect = titleRect
        if hoveredControl == .title {
            NSColor.labelColor.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
        }
        let truncating = NSMutableParagraphStyle()
        truncating.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(string: groupTitle, attributes: [
            .font: Self.titleFont,
            .foregroundColor: NSColor.labelColor.withAlphaComponent(0.75),
            .paragraphStyle: truncating,
        ])
        let textHeight = ceil(title.size().height)
        let textRect = CGRect(x: rect.minX + 6, y: (bounds.midY - textHeight / 2).rounded(), width: rect.width - 6 - 15, height: textHeight)
        title.draw(in: textRect)
        drawSymbol(
            "chevron.down",
            in: CGRect(x: rect.maxX - 15, y: rect.midY - 5, width: 9, height: 10),
            pointSize: 8,
            weight: .bold,
            color: .secondaryLabelColor
        )
    }

    /// The minimized group: the number of notes, with a small notes symbol above it.
    private func drawCount(in bounds: CGRect) {
        let text = NSAttributedString(string: "\(noteCount)", attributes: [
            .font: NSFont.systemFont(ofSize: round(bounds.height * 0.34), weight: .semibold).rounded,
            .foregroundColor: NSColor.labelColor,
        ])
        let size = text.size()
        let symbolHeight = round(bounds.height * 0.22)
        let total = symbolHeight + size.height - 2
        let top = bounds.midY + total / 2
        drawSymbol(
            "note.text",
            in: CGRect(x: bounds.midX - symbolHeight / 2, y: top - symbolHeight, width: symbolHeight, height: symbolHeight),
            pointSize: symbolHeight * 0.8,
            weight: .semibold,
            color: .secondaryLabelColor
        )
        text.draw(at: CGPoint(x: (bounds.midX - size.width / 2).rounded(), y: (top - total).rounded()))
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
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        face.needsDisplay = true
    }

    override func mouseMoved(with event: NSEvent) {
        let control = control(at: convert(event.locationInWindow, from: nil))
        guard control != hoveredControl else { return }
        hoveredControl = control
        face.needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        hoveredControl = nil
        face.needsDisplay = true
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
        case .title: onGroupMenu(titleRect)
        case .viewBubbles: onChooseStyle(.bubbles)
        case .viewMiniCards: onChooseStyle(.miniCards)
        case .close: onCloseAll()
        case .minimize: onMinimize()
        case .search: onSearch()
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
        case .title: "Grupo de notas exibido neste Mac"
        case .viewBubbles: "Ver como bolinhas (⌘1)"
        case .viewMiniCards: "Ver como mini cards (⌘2)"
        case .search: "Buscar notas (⌘F)"
        case .pin: keepOnTop ? "Deixar de manter por cima" : "Manter o Bilhetes por cima de tudo"
        case nil: ""
        }
    }

}

extension NSFont {
    /// The same font in SF Rounded (the system font otherwise).
    var rounded: NSFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return NSFont(descriptor: descriptor, size: pointSize) ?? self
    }
}
