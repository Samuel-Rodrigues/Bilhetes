import AppKit

/// Round, borderless panel for one note (every note has one). It never becomes key and does
/// not activate the app, so hovering a bubble does not steal focus from other apps. Where it
/// sits is decided by `NoteDock`. A ring marks a note whose card is open.
///
/// While the pointer rests on the bubble of a closed note, it grows sideways (toward the
/// middle of the screen) into a pill with the note's title and a summary; the circle part
/// stays where it was.
final class BubblePanel: NSPanel {
    let bubbleView = BubbleView()

    static let moveDuration: TimeInterval = 0.22

    private(set) var isExpanded = false
    private var extendsLeft = false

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
        contentView = bubbleView
        bubbleView.onHover = { [weak self] inside in
            guard let self else { return }
            // A closed note widens on hover: a bubble into a pill, a mini card into a row with
            // the date and the summary (the square only fits the title).
            setExpanded(inside && !bubbleView.isOpen, animated: true)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Frame of the circle, also while expanded (where the note opens from and what is saved).
    var circleFrame: CGRect {
        guard isExpanded else { return frame }
        return ScreenPlacement.bubbleCircle(inPill: frame, extendsLeft: extendsLeft)
    }

    func show(note: NoteModel, frame: CGRect, isOpen: Bool) {
        bubbleView.update(note: note)
        bubbleView.isOpen = isOpen
        isExpanded = false
        bubbleView.extendsLeft = false
        setFrame(frame, display: true)
        // Always "regardless": a plain orderFront from an app that is not active yet (at
        // launch, or launched in the background) is sometimes dropped, and the bubble never
        // shows. A bubble does not activate the app either way.
        orderFrontRegardless()
        invalidateShadow()
        #if DEBUG
        // `-debugExpandBubbles YES` shows every bubble expanded, to check the drawing.
        if UserDefaults.standard.bool(forKey: "debugExpandBubbles"), !isOpen {
            setExpanded(true, animated: false)
        }
        #endif
    }

    /// Grows the bubble a little around its center while it is lifted to be reordered.
    func lift() {
        setExpanded(false, animated: false)
        let grown = frame.insetBy(dx: -frame.width * 0.09, dy: -frame.height * 0.09)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().setFrame(grown, display: true)
        }
        orderFrontRegardless()
    }

    /// Follows the pointer while lifted (centered on it).
    func follow(_ point: CGPoint) {
        setFrameOrigin(CGPoint(x: point.x - frame.width / 2, y: point.y - frame.height / 2))
    }

    func setOpen(_ open: Bool) {
        guard open != bubbleView.isOpen else { return }
        bubbleView.isOpen = open
        if open {
            setExpanded(false, animated: true)
        }
    }

    /// Moves (and resizes) the circle to its place in the corner, sliding when `animated`.
    func move(to circle: CGRect, animated: Bool) {
        if isExpanded {
            // A pill whose bubble stays put stays open (the pointer may be on it).
            guard circle != circleFrame else { return }
            setExpanded(false, animated: false)
        }
        guard circle != frame else { return }
        guard animated, isVisible else {
            setFrame(circle, display: true)
            invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.moveDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animator().setFrame(circle, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor in self?.invalidateShadow() }
        })
    }

    func setExpanded(_ expanded: Bool, animated: Bool) {
        guard expanded != isExpanded, isVisible else { return }
        let circle = circleFrame
        let target: CGRect
        if expanded {
            let placement = ScreenPlacement.bubblePill(
                circle: circle,
                width: bubbleView.expandedWidth(diameter: circle.height),
                in: Screens.visibleFrame(for: circle)
            )
            extendsLeft = placement.extendsLeft
            bubbleView.extendsLeft = placement.extendsLeft
            target = placement.frame
            orderFrontRegardless() // Over the neighboring bubbles the pill may cover.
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
/// A click opens or closes the card; a drag moves the whole group (see `NoteDock`); holding
/// the bubble still for `liftDelay` lifts it out of the column, and dragging it then reorders
/// the notes; a right-click shows `makeMenu()`.
final class BubbleView: NSView {
    nonisolated static let dragThreshold: CGFloat = 3
    private static let hoverDelay: Duration = .milliseconds(150)
    static let liftDelay: Duration = .milliseconds(450)

    var onClick: () -> Void = {}
    var onDragBegan: () -> Void = {}
    /// How far the pointer went since the drag began.
    var onDragged: (CGVector) -> Void = { _ in }
    var onDragEnded: (CGVector) -> Void = { _ in }
    /// Held still long enough: the bubble is lifted to be reordered.
    var onLift: () -> Void = {}
    /// Pointer position (screen coordinates) while a lifted bubble is dragged.
    var onReorderMoved: (CGPoint) -> Void = { _ in }
    var onReorderEnded: () -> Void = {}
    var makeMenu: () -> NSMenu? = { nil }
    /// Pointer entered (`true`) or left (`false`), after a short delay for entering.
    var onHover: (Bool) -> Void = { _ in }
    /// Which side the pill grows to (the circle stays on the other end).
    var extendsLeft = false {
        didSet { face.needsDisplay = true }
    }
    /// The note's card is open. Like a selected toolbar button: open is solid color with a
    /// white letter, closed is light (a hint of the color, a fine outline, a colored letter).
    var isOpen = false {
        didSet {
            guard isOpen != oldValue else { return }
            setAccessibilityValue(isOpen ? "Aberta" : "Fechada")
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            face.layer?.add(fade, forKey: "openState")
            face.needsDisplay = true
        }
    }

    /// Room between the glass and the panel edge (the panel's shadow needs it).
    static let ringGap: CGFloat = 3

    /// A round bubble or a mini card (set by the window controller from the settings).
    var style: BubbleStyle = .bubbles {
        didSet {
            guard style != oldValue else { return }
            needsLayout = true
            face.needsDisplay = true
        }
    }

    static let miniCardRadius: CGFloat = 10

    private let face = GlassFaceView()
    private lazy var glass = Glass.host(face, cornerRadius: 20)

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(glass)
        face.wantsLayer = true
        face.drawer = { [weak self] rect in self?.drawContent(in: rect) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        // Set here, not with autoresizing: the view starts out with a zero frame.
        glass.frame = bounds.insetBy(dx: Self.ringGap, dy: Self.ringGap)
        Glass.setCornerRadius(style == .miniCards ? Self.miniCardRadius : glass.frame.height / 2, of: glass)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Glass.setTint(color.accent.withAlphaComponent(0.6), of: glass)
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        needsLayout = true
    }

    private var color: NoteColor = .yellow
    private var initial = ""
    private var title = ""
    private var summary = ""
    /// Short edit date for the mini card's second line ("08:15", "Ontem", "seg.").
    private var dateLabel = ""
    private var pressLocation: CGPoint?
    private var isDragging = false
    private var isLifted = false
    private var liftTask: Task<Void, Never>?
    private var hoverTask: Task<Void, Never>?
    private var trackingArea: NSTrackingArea?

    func update(note: NoteModel) {
        color = note.color
        initial = note.initial
        title = note.title
        summary = note.summary
        dateLabel = NoteModel.listDateLabel(for: note.updatedAt)
        setAccessibilityLabel(summary.isEmpty ? "Nota: \(title)" : "Nota: \(title). \(summary)")
        Glass.setTint(color.accent.withAlphaComponent(0.6), of: glass)
        face.needsDisplay = true
    }

    /// Pill width that fits the title and summary (within limits).
    func expandedWidth(diameter: CGFloat) -> CGFloat {
        let secondLine = style == .miniCards ? NoteModel.listLine(date: dateLabel, summary: summary) : summary
        let textWidth = max(
            (title as NSString).size(withAttributes: [.font: Self.titleFont]).width,
            (secondLine as NSString).size(withAttributes: [.font: Self.summaryFont]).width
        ) + (style == .miniCards ? 12 : 0)
        return ScreenPlacement.bubblePillWidth(textWidth: textWidth + 2 * Self.ringGap, diameter: diameter)
    }

    private static let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    /// Keeps the white letter readable on light colors (yellow).
    private static let glyphShadow: NSShadow = {
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1.5
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        return shadow
    }()
    private static let summaryFont = NSFont.systemFont(ofSize: 11.5)

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        Glass.setTint(color.accent.withAlphaComponent(0.6), of: glass)
        needsDisplay = true
        face.needsDisplay = true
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

    nonisolated static func isDrag(from start: CGPoint, to current: CGPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) > dragThreshold
    }

    override func mouseEntered(with event: NSEvent) {
        guard !isDragging, !isLifted else { return }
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
        guard !isDragging, !isLifted else { return }
        onHover(false)
    }

    // MARK: Drawing

    /// Initial in the circle end, title and summary beside it in a pill (glass coordinates).
    private func drawContent(in bounds: CGRect) {
        let radius = style == .miniCards ? Self.miniCardRadius : bounds.height / 2
        Glass.fillLightBase(NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius))
        if style == .miniCards {
            drawMiniCard(in: bounds)
            return
        }
        let diameter = bounds.height
        // The note's system color over the glass, like a Reminders list icon (`tintColor`
        // alone barely shows on panels that are not key); the glass keeps its edge light.
        // In a pill only the circle end is colored; the title and summary sit on plain glass.
        let circle = extendsLeft
            ? CGRect(x: bounds.maxX - diameter, y: 0, width: diameter, height: diameter)
            : CGRect(x: 0, y: 0, width: diameter, height: diameter)
        let inset: CGFloat = bounds.width > diameter + 1 ? 3 : 0
        let disc = NSBezierPath(ovalIn: circle.insetBy(dx: inset + 0.75, dy: inset + 0.75))
        if isOpen {
            color.accent.withAlphaComponent(0.95).setFill()
            disc.fill()
        } else {
            color.accent.withAlphaComponent(0.14).setFill()
            disc.fill()
            color.accent.withAlphaComponent(0.6).setStroke()
            disc.lineWidth = 1.5
            disc.stroke()
        }
        let glyphColor: NSColor = isOpen ? .white : color.ink
        if !initial.isEmpty {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: round(diameter * 0.42), weight: .bold).rounded,
                .foregroundColor: glyphColor,
            ]
            if isOpen {
                attributes[.shadow] = Self.glyphShadow
            }
            let text = NSAttributedString(string: initial, attributes: attributes)
            let size = text.size()
            text.draw(at: CGPoint(x: (circle.midX - size.width / 2).rounded(), y: (circle.midY - size.height / 2).rounded()))
        } else {
            // A blank note: a small pencil instead of a letter.
            let side = round(diameter * 0.36)
            let configuration = NSImage.SymbolConfiguration(pointSize: side, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [glyphColor]))
            if let pencil = NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?.withSymbolConfiguration(configuration) {
                let size = pencil.size
                pencil.draw(in: CGRect(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2, width: size.width, height: size.height))
            }
        }

        // Title and summary, only once there is room for them (also during the animation).
        let textRect = extendsLeft
            ? CGRect(x: 16, y: 0, width: bounds.width - diameter - 16, height: diameter)
            : CGRect(x: diameter, y: 0, width: bounds.width - diameter - 16, height: diameter)
        guard textRect.width > 24 else { return }
        drawText(in: textRect, secondLine: summary)
    }

    /// List row of the column (decision of 08/12/2026): neutral glass for every note, with a
    /// dot in the note's color; an open note gets an outline in its color (and a faint wash)
    /// instead of the card's pastel, so the row reads as the index and the card as the paper.
    private func drawMiniCard(in bounds: CGRect) {
        let radius = Self.miniCardRadius
        if isOpen {
            color.accent.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1)
            outline.lineWidth = 2
            color.accent.setStroke()
            outline.stroke()
        } else {
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius - 0.5, yRadius: radius - 0.5)
            outline.lineWidth = 1
            NSColor.black.withAlphaComponent(0.1).setStroke()
            outline.stroke()
        }
        // Square tile: the title in up to three lines, after a dot on the first line. Hovering a
        // closed one widens it to a row with the date and the summary.
        guard bounds.width > bounds.height + 1 else {
            drawTileTitle(in: bounds)
            return
        }
        let dot = CGRect(x: bounds.minX + 12, y: bounds.midY - 4, width: 8, height: 8)
        color.accent.setFill()
        NSBezierPath(ovalIn: dot).fill()
        let textX = bounds.minX + 27
        drawText(
            in: CGRect(x: textX, y: bounds.minY, width: bounds.maxX - textX - 10, height: bounds.height),
            secondLine: NoteModel.listLine(date: dateLabel, summary: summary)
        )
    }

    private static let tileFont = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
    private static let tileInset: CGFloat = 5
    private static let tileDot: CGFloat = 6

    /// The dot on its own row at the top, then the title in up to three lines, hyphenated
    /// so long words ("Publicação") break at a syllable instead of anywhere.
    private func drawTileTitle(in bounds: CGRect) {
        let inset = Self.tileInset
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let dot = CGRect(x: rect.minX, y: rect.maxY - Self.tileDot, width: Self.tileDot, height: Self.tileDot)
        color.accent.setFill()
        NSBezierPath(ovalIn: dot).fill()

        let font = Self.tileFont
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.hyphenationFactor = 1
        // Slightly tight lines, so three fit in the tile.
        paragraph.minimumLineHeight = 12
        paragraph.maximumLineHeight = 12
        let text = NSAttributedString(string: title, attributes: [
            .font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph,
        ])
        let textRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - Self.tileDot - 2)
        text.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    private func drawText(in rect: CGRect, secondLine: String) {
        let truncating = NSMutableParagraphStyle()
        truncating.lineBreakMode = .byTruncatingTail
        let titleText = NSAttributedString(string: title, attributes: [
            .font: Self.titleFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: truncating,
        ])
        let summaryText = NSAttributedString(string: secondLine, attributes: [
            .font: Self.summaryFont, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: truncating,
        ])
        let titleHeight = ceil(Self.titleFont.ascender - Self.titleFont.descender)
        let summaryHeight = ceil(Self.summaryFont.ascender - Self.summaryFont.descender)
        if secondLine.isEmpty {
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
        pressLocation = NSEvent.mouseLocation
        isDragging = false
        isLifted = false
        liftTask?.cancel()
        liftTask = Task { [weak self] in
            try? await Task.sleep(for: Self.liftDelay)
            guard !Task.isCancelled, let self, pressLocation != nil, !isDragging else { return }
            isLifted = true
            hoverTask?.cancel()
            hoverTask = nil
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            onLift()
        }
    }

    /// Before the bubble is lifted, moving past `dragThreshold` drags the whole group; once
    /// lifted, it drags only this bubble to a new place in the order.
    override func mouseDragged(with event: NSEvent) {
        guard let start = pressLocation else { return }
        let now = NSEvent.mouseLocation
        if isLifted {
            onReorderMoved(now)
            return
        }
        if !isDragging {
            guard Self.isDrag(from: start, to: now) else { return }
            isDragging = true
            liftTask?.cancel()
            hoverTask?.cancel()
            hoverTask = nil
            onDragBegan()
        }
        onDragged(CGVector(dx: now.x - start.x, dy: now.y - start.y))
    }

    /// A click opens or closes the card, unless the pointer was released outside the bubble.
    override func mouseUp(with event: NSEvent) {
        liftTask?.cancel()
        liftTask = nil
        defer {
            pressLocation = nil
            isDragging = false
            isLifted = false
        }
        guard let start = pressLocation else { return }
        if isLifted {
            onReorderEnded()
        } else if isDragging {
            let now = NSEvent.mouseLocation
            onDragEnded(CGVector(dx: now.x - start.x, dy: now.y - start.y))
        } else if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        hoverTask?.cancel()
        return makeMenu()
    }
}
