import AppKit

/// Lays out every bubble and every open card in the corner chosen in the settings, on the
/// main screen (the one with the menu bar): a column of bubbles (one per note, in
/// `NoteStore.bubbleOrder`) and beside it a column of open cards (`NoteStore.openOrder`).
/// Cards cannot be moved; only their height changes. Re-run `relayout` after anything that
/// adds, removes, opens, closes or resizes a note; what changes place slides there.
final class NoteDock {
    let settings: BubbleSettings
    private let store: NoteStore

    /// Moves one note's bubble and, when open, its card (set by `NoteWindowManager`).
    var place: (NoteModel, _ placement: Placement, _ animated: Bool) -> Void = { _, _, _ in }
    var showSettings: () -> Void = {}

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

    private func placements() -> [UUID: Placement] {
        let bubbles = store.bubbleOrder
        let open = store.openOrder
        let desk = ScreenPlacement.desk(
            bubbleCount: bubbles.count,
            cardHeights: open.map { $0.frame.height > 0 ? $0.frame.height : ScreenPlacement.defaultCardHeight },
            diameter: settings.size.diameter,
            corner: settings.corner,
            in: Screens.primary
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
            corners.addItem(actionMenuItem(corner.title, checked: corner == settings.corner) { [weak self] in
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
