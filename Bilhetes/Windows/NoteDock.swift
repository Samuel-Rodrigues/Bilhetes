import AppKit

/// Lays out every bubble and every open card as one group: a column of bubbles (one per note,
/// in `NoteStore.bubbleOrder`) and beside it a column of open cards (`NoteStore.openOrder`).
/// The group sits in the corner chosen in the settings, on the main screen (the one with the
/// menu bar), or where it was dragged to: dragging any bubble moves the whole group. Cards
/// cannot be moved on their own; each keeps the size it was resized to. Re-run `relayout`
/// after anything that adds, removes, opens, closes or resizes a note; what changes place
/// slides there. Holding a bubble still lifts it, and dragging it then reorders the notes
/// (the open cards follow the order of their bubbles). The group bar (`GroupBarPanel`) sits
/// first, at the anchor; while the group is minimized it is the only thing on screen.
final class NoteDock {
    let settings: BubbleSettings
    private let store: NoteStore
    let bar = GroupBarPanel()
    /// The "+" after the last bubble.
    let addButton = AddNotePanel()

    /// Moves one note's bubble and, when open, its card (set by `NoteWindowManager`).
    var place: (NoteModel, _ placement: Placement, _ animated: Bool) -> Void = { _, _, _ in }
    var showSettings: () -> Void = {}
    /// The bar's red button (set by `NoteWindowManager`).
    var closeAllCards: () -> Void = {}
    /// The "+" after the last bubble (set by `NoteWindowManager`).
    var newNote: () -> Void = {}
    /// Moves a note to a group and updates what is on screen (set by `NoteWindowManager`).
    var moveNoteToGroup: (NoteModel, String?) -> Void = { _, _ in }
    /// The magnifying glass on the bar (set by `NoteWindowManager`).
    var showSearch: () -> Void = {}
    /// Called before the relayout that follows a settings change (levels, minimizing).
    var onSettingsChange: () -> Void = {}
    /// Every bubble and every open card (set by `NoteWindowManager`), moved together while dragging.
    var groupWindows: () -> [NSWindow] = { [] }
    private var dragStart: [(window: NSWindow, origin: CGPoint)] = []

    struct Placement: Equatable {
        var bubble: CGRect
        /// `nil` while the card is closed.
        var card: CGRect?
        /// `false` for a bubble being reordered: it follows the pointer instead.
        var movesBubble = true
        /// `false` for an open note in the mini card column: its card stands for it there.
        var showsBubble = true
    }

    init(store: NoteStore, settings: BubbleSettings) {
        self.store = store
        self.settings = settings
        settings.onChange = { [weak self] in
            self?.onSettingsChange()
            self?.relayout()
        }
        let view = bar.barView
        view.onCloseAll = { [weak self] in self?.closeAllCards() }
        view.onMinimize = { [weak self] in self?.settings.isMinimized = true }
        view.onRestore = { [weak self] in self?.settings.isMinimized = false }
        view.onToggleKeepOnTop = { [weak self] in self?.settings.keepOnTop.toggle() }
        view.onSearch = { [weak self] in self?.showSearch() }
        view.onGroupMenu = { [weak self] rect in
            guard let self else { return }
            groupMenu().popUp(positioning: nil, at: CGPoint(x: rect.minX, y: rect.minY - 4), in: bar.barView)
        }
        view.onDragBegan = { [weak self] in self?.beginGroupDrag() }
        view.onDragged = { [weak self] in self?.dragGroup(by: $0) }
        view.onDragEnded = { [weak self] in self?.endGroupDrag(by: $0) }
        view.makeMenu = { [weak self] in self?.menu(for: nil, toggle: nil) }
        let add = addButton.addView
        add.onClick = { [weak self] in self?.newNote() }
        add.onDragBegan = { [weak self] in self?.beginGroupDrag() }
        add.onDragged = { [weak self] in self?.dragGroup(by: $0) }
        add.onDragEnded = { [weak self] in self?.endGroupDrag(by: $0) }
        add.makeMenu = { [weak self] in self?.menu(for: nil, toggle: nil) }
    }

    /// Notes of the group shown on this Mac (every note when "Todos" is shown).
    func isVisible(_ note: NoteModel) -> Bool {
        settings.visibleGroup == nil || NoteGroups.same(note.group, settings.visibleGroup)
    }

    /// The visible notes, in their order.
    var visibleOrder: [NoteModel] {
        store.bubbleOrder.filter(isVisible)
    }

    /// With mini cards an open note leaves the column (decision of 08/12/2026): its card
    /// shows it is open, and the column lists only the closed ones. Bubbles stay for all.
    var hidesOpenNotes: Bool { settings.style == .miniCards }

    /// The notes that have a place in the column, in order.
    var columnOrder: [NoteModel] {
        inColumn(visibleOrder)
    }

    private func inColumn(_ order: [NoteModel]) -> [NoteModel] {
        hidesOpenNotes ? order.filter(\.isCollapsed) : order
    }

    /// Where `note`'s bubble and card go right now.
    func placement(for note: NoteModel) -> Placement {
        placements()[note.id] ?? Placement(bubble: .zero, card: nil)
    }

    /// Places everything, in `order` (the notes' order unless a reorder is being previewed);
    /// `skipping` leaves one note's card alone (the one being resized), `skippingBubble` one
    /// bubble (the one being reordered).
    func relayout(
        animated: Bool = true,
        order: [NoteModel]? = nil,
        skipping skipped: UUID? = nil,
        skippingBubble: UUID? = nil
    ) {
        placeBar(animated: animated)
        let all = placements(order: order)
        for note in store.notes {
            guard var placement = all[note.id] else { continue }
            if note.id == skipped {
                placement.card = nil
            }
            if note.id == skippingBubble {
                placement.movesBubble = false
            }
            place(note, placement, animated)
        }
    }

    /// The bar at the anchor (or the single bubble of a minimized group), and the "+" after
    /// the last bubble (hidden while the group is minimized).
    private func placeBar(animated: Bool) {
        if settings.isMinimized {
            addButton.orderOut(nil)
        } else {
            let desk = layout(order: visibleOrder).desk
            if let slot = desk.bubbles.last {
                // With mini cards the "+" is a low tile at the top of its slot.
                let frame = settings.style == .miniCards
                    ? CGRect(x: slot.minX, y: slot.maxY - min(slot.height, 32), width: slot.width, height: min(slot.height, 32))
                    : slot
                addButton.place(at: frame, style: settings.style, keepOnTop: settings.keepOnTop, animated: animated)
            }
        }
        bar.place(
            at: barFrame,
            minimized: settings.isMinimized,
            noteCount: visibleOrder.count,
            keepOnTop: settings.keepOnTop,
            groupTitle: settings.visibleGroup ?? "Todos",
            animated: animated
        )
    }

    // MARK: Groups

    /// Every group: those of the notes, those created on this Mac, and the one shown.
    var allGroups: [String] {
        NoteGroups.sorted(store.groups + settings.localGroups + [settings.visibleGroup].compactMap { $0 })
    }

    /// The bar title's menu: which group this Mac shows, a new group, the Ajustes.
    func groupMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(actionMenuItem("Todos", checked: settings.visibleGroup == nil) { [weak self] in
            self?.settings.visibleGroup = nil
        })
        let groups = allGroups
        if !groups.isEmpty {
            menu.addItem(.separator())
        }
        for group in groups {
            menu.addItem(actionMenuItem(group, checked: NoteGroups.same(group, settings.visibleGroup)) { [weak self] in
                self?.settings.visibleGroup = group
            })
        }
        menu.addItem(.separator())
        menu.addItem(actionMenuItem("Novo Grupo…") { [weak self] in
            guard let self, let name = askNewGroup() else { return }
            settings.visibleGroup = name
        })
        menu.addItem(actionMenuItem("Gerenciar Grupos…") { [weak self] in self?.showSettings() })
        return menu
    }

    func moveNote(_ note: NoteModel, toGroup group: String?) {
        moveNoteToGroup(note, group)
    }

    /// Asks for a new group's name and keeps it on this Mac until a note is in it.
    func askNewGroup() -> String? {
        guard let name = GroupPrompt.askName(
            title: "Novo grupo",
            message: "Notas novas entram no grupo que está sendo exibido.",
            button: "Criar"
        ) else { return nil }
        let existing = allGroups.first { NoteGroups.same($0, name) }
        if existing == nil {
            settings.localGroups = NoteGroups.sorted(settings.localGroups + [name])
        }
        return existing ?? name
    }

    private var barFrame: CGRect {
        if settings.isMinimized {
            return ScreenPlacement.minimizedBubble(
                diameter: settings.size.diameter,
                corner: settings.corner,
                anchor: settings.anchor,
                in: screen
            )
        }
        return layout(order: visibleOrder).desk.bar ?? .zero
    }

    // MARK: Reordering

    /// The lifted note, its bubble, and the place it would go if dropped now.
    private var reorder: (note: NoteModel, panel: BubblePanel, index: Int)?

    /// The bubble of `note` was held still: it is lifted out of the column.
    func beginReorder(_ note: NoteModel, panel: BubblePanel) {
        guard let index = columnOrder.firstIndex(where: { $0.id == note.id }) else { return }
        reorder = (note, panel, index)
        panel.lift()
    }

    /// The lifted bubble follows the pointer; the others (and the open cards) make room
    /// where it would go.
    func reorderMove(to point: CGPoint) {
        guard var current = reorder else { return }
        current.panel.follow(point)
        let column = columnOrder
        let slots = Array(layout(order: visibleOrder).desk.bubbles.prefix(column.count)) // Not the "+".
        let index = ScreenPlacement.nearestSlot(to: point, in: slots)
        guard index != current.index else { return }
        current.index = index
        reorder = current
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        relayout(order: previewOrder(moving: current.note, to: index), skippingBubble: current.note.id)
    }

    /// Dropped: the new order is kept, and the bubble slides into its place.
    func endReorder() {
        guard let current = reorder else { return }
        reorder = nil
        store.move(current.note, to: current.index, among: columnOrder)
        relayout()
    }

    /// Every visible note in order, with `note` moved to `index` of the column (open notes
    /// that are not in the column keep their places).
    private func previewOrder(moving note: NoteModel, to index: Int) -> [NoteModel] {
        var column = columnOrder
        guard let from = column.firstIndex(where: { $0.id == note.id }) else { return visibleOrder }
        column.insert(column.remove(at: from), at: min(index, column.count - 1))
        var moved = column.makeIterator()
        let ids = Set(column.map(\.id))
        return visibleOrder.map { ids.contains($0.id) ? moved.next() ?? $0 : $0 }
    }

    /// The screen the group is on: the main one, or the one it was dragged to (if that screen
    /// is gone, the main one again).
    private var screen: CGRect {
        guard let anchor = settings.anchor else { return Screens.primary }
        return Screens.visibleFrames.first { $0.insetBy(dx: -1, dy: -1).contains(anchor) } ?? Screens.primary
    }

    // MARK: Dragging the group

    func beginGroupDrag() {
        dragStart = ([bar] + (settings.isMinimized ? [] : [addButton] + groupWindows())).map { ($0, $0.frame.origin) }
    }

    /// Moves everything by how far the pointer went since the drag began.
    func dragGroup(by delta: CGVector) {
        for item in dragStart {
            item.window.setFrameOrigin(CGPoint(x: item.origin.x + delta.dx, y: item.origin.y + delta.dy))
        }
    }

    /// Drops the group: it stays where it was let go (pulled to a close edge) and then grows
    /// toward the middle of that screen. Dropped right into a corner, it is the same as picking
    /// that corner.
    func endGroupDrag(by delta: CGVector) {
        dragStart = []
        // The bar (or the minimized bubble) is what sits at the anchor.
        let moved = barFrame.offsetBy(dx: delta.dx, dy: delta.dy)
        let target = Screens.visibleFrame(for: moved)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: moved, in: target)
        if target == Screens.primary, dropped.anchor == ScreenPlacement.cornerAnchor(dropped.corner, in: target) {
            settings.corner = dropped.corner
        } else {
            settings.move(to: dropped.anchor, growingAs: dropped.corner)
        }
        relayout() // Also when nothing changed: the windows are where the pointer left them.
    }

    /// `order`: the visible notes in order. Returns the notes with a place in the column,
    /// the open ones (cards, in the same order) and where everything goes.
    private func layout(order: [NoteModel]) -> (order: [NoteModel], open: [NoteModel], desk: ScreenPlacement.Desk) {
        let open = order.filter { !$0.isCollapsed }
        let column = inColumn(order)
        let desk = ScreenPlacement.desk(
            bubbleCount: column.count + 1, // The last slot is the "+".
            cardSizes: open.map(\.frame.size),
            diameter: settings.slotHeight,
            slotWidth: settings.slotWidth,
            slotSpacing: settings.slotSpacing,
            corner: settings.corner,
            anchor: settings.anchor,
            bar: ScreenPlacement.groupBarSize,
            in: screen
        )
        return (column, open, desk)
    }

    private func placements(order: [NoteModel]? = nil) -> [UUID: Placement] {
        let (bubbles, open, desk) = layout(order: order ?? visibleOrder)
        var result: [UUID: Placement] = [:]
        for (note, frame) in zip(bubbles, desk.bubbles) {
            result[note.id] = Placement(bubble: frame, card: nil)
        }
        for (note, frame) in zip(open, desk.cards) {
            if result[note.id] == nil {
                result[note.id] = Placement(bubble: .zero, card: nil, showsBubble: false)
            }
            result[note.id]?.card = frame
        }
        return result
    }

    /// Right-click menu of a bubble (with `note`) or of the group bar (without).
    func menu(for note: NoteModel?, toggle: (() -> Void)?) -> NSMenu {
        let menu = NSMenu()
        if let note, let toggle {
            menu.addItem(actionMenuItem(note.isCollapsed ? "Abrir Nota" : "Fechar Nota", handler: toggle))
            let groups = NSMenu()
            groups.addItem(actionMenuItem("Sem Grupo", checked: note.group == nil) { [weak self] in
                self?.moveNote(note, toGroup: nil)
            })
            if !allGroups.isEmpty {
                groups.addItem(.separator())
            }
            for group in allGroups {
                groups.addItem(actionMenuItem(group, checked: NoteGroups.same(note.group, group)) { [weak self] in
                    self?.moveNote(note, toGroup: group)
                })
            }
            groups.addItem(.separator())
            groups.addItem(actionMenuItem("Novo Grupo…") { [weak self] in
                guard let self, let name = askNewGroup() else { return }
                moveNote(note, toGroup: name)
            })
            let groupsItem = NSMenuItem(title: "Mover para o Grupo", action: nil, keyEquivalent: "")
            groupsItem.submenu = groups
            menu.addItem(groupsItem)
            menu.addItem(.separator())
        }
        menu.addItem(actionMenuItem("Manter Bilhetes por Cima", checked: settings.keepOnTop) { [weak self] in
            self?.settings.keepOnTop.toggle()
        })
        menu.addItem(.separator())

        let corners = NSMenu()
        for corner in BubbleCorner.allCases {
            corners.addItem(actionMenuItem(corner.title, checked: settings.anchor == nil && corner == settings.corner) { [weak self] in
                self?.settings.corner = corner
            })
        }
        let cornersItem = NSMenuItem(title: "Posição das Bolinhas", action: nil, keyEquivalent: "")
        cornersItem.submenu = corners
        menu.addItem(cornersItem)

        let sizes = NSMenu()
        for size in BubbleSize.allCases {
            sizes.addItem(actionMenuItem(size.title, checked: size == settings.size) { [weak self] in
                self?.settings.size = size
            })
        }
        let styles = NSMenu()
        for style in BubbleStyle.allCases {
            styles.addItem(actionMenuItem(style.title, checked: style == settings.style) { [weak self] in
                self?.settings.style = style
            })
        }
        let stylesItem = NSMenuItem(title: "Estilo", action: nil, keyEquivalent: "")
        stylesItem.submenu = styles
        menu.addItem(stylesItem)

        let sizesItem = NSMenuItem(title: "Tamanho das Bolinhas", action: nil, keyEquivalent: "")
        sizesItem.submenu = sizes
        menu.addItem(sizesItem)

        menu.addItem(.separator())
        menu.addItem(actionMenuItem("Ajustes…") { [weak self] in self?.showSettings() })
        return menu
    }
}

/// Menu item that runs a closure. NSMenuItem's initializers are nonisolated, so instead of
/// subclassing, the item keeps a small target object in `representedObject`.
@MainActor
func actionMenuItem(_ title: String, checked: Bool = false, handler: @escaping () -> Void) -> NSMenuItem {
    let action = MenuAction(handler)
    let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: "")
    item.target = action
    item.representedObject = action // `target` is weak.
    item.state = checked ? .on : .off
    return item
}

final class MenuAction: NSObject {
    private let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func run() {
        handler()
    }
}
