import AppKit

/// Lays out every bubble and every open card as one group: a column of bubbles (one per note,
/// in `NoteStore.bubbleOrder`) and beside it a column of open cards (`NoteStore.openOrder`).
/// The group sits in the corner chosen in the settings, on the main screen (the one with the
/// menu bar), or where it was dragged to: dragging any bubble moves the whole group. Cards
/// cannot be moved on their own; each keeps the size it was resized to. Re-run `relayout`
/// after anything that adds, removes, opens, closes or resizes a note; what changes place
/// slides there.
final class NoteDock {
    let settings: BubbleSettings
    private let store: NoteStore

    /// Moves one note's bubble and, when open, its card (set by `NoteWindowManager`).
    var place: (NoteModel, _ placement: Placement, _ animated: Bool) -> Void = { _, _, _ in }
    var showSettings: () -> Void = {}
    /// Every bubble and every open card (set by `NoteWindowManager`), moved together while dragging.
    var groupWindows: () -> [NSWindow] = { [] }
    private var dragStart: [(window: NSWindow, origin: CGPoint)] = []

    struct Placement: Equatable {
        var bubble: CGRect
        /// `nil` while the card is closed.
        var card: CGRect?
    }

    init(store: NoteStore, settings: BubbleSettings) {
        self.store = store
        self.settings = settings
        settings.onChange = { [weak self] in self?.relayout() }
    }

    /// Where `note`'s bubble and card go right now.
    func placement(for note: NoteModel) -> Placement {
        placements()[note.id] ?? Placement(bubble: .zero, card: nil)
    }

    /// Places everything; `skipping` leaves one note's card alone (the one being resized).
    func relayout(animated: Bool = true, skipping skipped: UUID? = nil) {
        let all = placements()
        for note in store.notes {
            guard var placement = all[note.id] else { continue }
            if note.id == skipped {
                placement.card = nil
            }
            place(note, placement, animated)
        }
    }

    /// The screen the group is on: the main one, or the one it was dragged to (if that screen
    /// is gone, the main one again).
    private var screen: CGRect {
        guard let anchor = settings.anchor else { return Screens.primary }
        return Screens.visibleFrames.first { $0.insetBy(dx: -1, dy: -1).contains(anchor) } ?? Screens.primary
    }

    // MARK: Dragging the group

    func beginGroupDrag() {
        dragStart = groupWindows().map { ($0, $0.frame.origin) }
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
        guard let first = store.bubbleOrder.first else { return }
        let moved = placement(for: first).bubble.offsetBy(dx: delta.dx, dy: delta.dy)
        let target = Screens.visibleFrame(for: moved)
        let dropped = ScreenPlacement.droppedGroup(firstBubble: moved, in: target)
        if target == Screens.primary, dropped.anchor == ScreenPlacement.cornerAnchor(dropped.corner, in: target) {
            settings.corner = dropped.corner
        } else {
            settings.move(to: dropped.anchor, growingAs: dropped.corner)
        }
        relayout() // Also when nothing changed: the windows are where the pointer left them.
    }

    private func placements() -> [UUID: Placement] {
        let bubbles = store.bubbleOrder
        let open = store.openOrder
        let desk = ScreenPlacement.desk(
            bubbleCount: bubbles.count,
            cardSizes: open.map(\.frame.size),
            diameter: settings.size.diameter,
            corner: settings.corner,
            anchor: settings.anchor,
            in: screen
        )
        var result: [UUID: Placement] = [:]
        for (note, frame) in zip(bubbles, desk.bubbles) {
            result[note.id] = Placement(bubble: frame, card: nil)
        }
        for (note, frame) in zip(open, desk.cards) {
            result[note.id]?.card = frame
        }
        return result
    }

    /// Right-click menu of a bubble.
    func menu(for note: NoteModel, toggle: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(actionMenuItem(note.isCollapsed ? "Abrir Nota" : "Fechar Nota", handler: toggle))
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
