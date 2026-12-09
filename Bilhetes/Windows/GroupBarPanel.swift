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
    /// `opensOnHover`: the group folded by itself (pin off), so resting the pointer on the
    /// bubble opens it. The single bubble always floats above every window, on every Space,
    /// pinned or not (decision of 09/12/2026), so it can always be reached.
    func place(at frame: CGRect, minimized: Bool, opensOnHover: Bool = false, noteCount: Int, keepOnTop: Bool, groupTitle: String, animated: Bool) {
        barView.groupTitle = groupTitle
        // Turning into the single bubble (or back) goes with the pieces flying in or out.
        let reshaping = minimized != barView.isMinimized && GatherEffect.isEnabled
        barView.isMinimized = minimized
        barView.opensOnHover = opensOnHover
        barView.noteCount = noteCount
        barView.keepOnTop = keepOnTop
        level = .floating // Like the cards (`NoteWindowController.applyLevel`).
        collectionBehavior = keepOnTop || minimized
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            : [.managed, .fullScreenNone, .ignoresCycle]
        if animated, isVisible, frame != self.frame {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = reshaping ? GatherEffect.duration : BubblePanel.moveDuration
                context.timingFunction = reshaping
                    ? (minimized ? GatherEffect.gatherTiming : GatherEffect.spreadTiming)
                    : CAMediaTimingFunction(name: .easeInEaseOut)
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
    /// The pointer came onto (`true`) or left (`false`) the single bubble.
    var onSingleBubbleHover: (Bool) -> Void = { _ in }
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
    /// Folded by itself: the pointer opens it (otherwise only a click does).
    var opensOnHover = false {
        didSet { if opensOnHover != oldValue { refresh() } }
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

    private enum Control {
        case close, minimize, title, search, pin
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
        let notes = "Bilhetes: \(noteCount) \(noteCount == 1 ? "nota" : "notas")."
        toolTip = isMinimized
            ? (opensOnHover ? "\(notes) Passe o mouse para abrir." : "\(notes) Clique para mostrar.")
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
        case .search: CGRect(x: bounds.maxX - Self.inset - 18 - 8 - 18, y: (bounds.midY - 9).rounded(), width: 18, height: 18)
        case .pin: CGRect(x: bounds.maxX - Self.inset - 18, y: (bounds.midY - 9).rounded(), width: 18, height: 18)
        }
    }

    private func control(at point: CGPoint) -> Control? {
        guard !isMinimized else { return nil }
        return [Control.close, .minimize, .search, .pin, .title].first { rect(for: $0).insetBy(dx: -3, dy: -4).contains(point) }
    }

    // MARK: Drawing

    override func layout() {
        super.layout()
        glass.frame = bounds // Not autoresizing: the view starts out with a zero frame.
        face.needsDisplay = true // Its drawing depends on the shape (see `drawContent`).
        Glass.setCornerRadius(bounds.height / 2, of: glass)
        removeAllToolTips()
        if !isMinimized {
            for control in [Control.close, .minimize, .title, .search, .pin] {
                addToolTip(rect(for: control).insetBy(dx: -3, dy: -4), owner: self, userData: nil)
            }
        }
    }

    private func drawContent(in bounds: CGRect) {
        Glass.fillLightBase(NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2))
        if isMinimized {
            // Only once it is round: on the way from the bar, just the glass.
            if bounds.width <= bounds.height * 1.2 {
                drawCount(in: bounds)
            }
            return
        }
        // Growing out of the bubble: the buttons appear once there is room for them.
        guard bounds.width >= ScreenPlacement.groupBarSize.width - 1 else { return }
        drawDot(.close, color: Self.red, glyph: "xmark")
        drawDot(.minimize, color: Self.yellow, glyph: "minus")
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

    /// Between the window buttons and the search button. (The bubbles / mini cards buttons
    /// left the bar on 08/12/2026 so the group name fits; they stay in Visualizar, ⌘1/⌘2.)
    private var titleSpace: CGRect {
        let minX = Self.inset + 2 * Self.dot + 8 + 10
        let maxX = rect(for: .search).minX - 8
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
        if isMinimized { onSingleBubbleHover(true) }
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
        onSingleBubbleHover(false)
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
        case .search: "Buscar notas (⌘F)"
        case .pin: keepOnTop
            ? "Desafixar: o Bilhetes se recolhe na bolinha quando o mouse sai"
            : "Fixar: manter o Bilhetes sempre aberto, em todas as mesas"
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
