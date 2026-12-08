import AppKit

/// Lines up every bubble in the corner chosen in the settings, on the main screen (the one
/// with the menu bar), in `NoteStore.bubbleOrder`. Re-run after anything that adds, removes
/// or resizes a bubble; bubbles that change place slide there.
final class BubbleDock {
    let settings: BubbleSettings
    private let store: NoteStore

    /// Moves one note's bubble (set by `NoteWindowManager`).
    var placeBubble: (NoteModel, CGRect, _ animated: Bool) -> Void = { _, _, _ in }
    var showSettings: () -> Void = {}

    init(store: NoteStore, settings: BubbleSettings) {
        self.store = store
        self.settings = settings
        settings.onChange = { [weak self] in self?.bubblesChanged() }
    }

    /// Where `note`'s bubble goes; for a note not collapsed yet, the next free place.
    func frame(for note: NoteModel) -> CGRect {
        var order = store.bubbleOrder
        if !order.contains(where: { $0.id == note.id }) {
            order.append(note)
        }
        let index = order.firstIndex { $0.id == note.id } ?? 0
        return frames(count: order.count)[index]
    }

    func bubblesChanged(animated: Bool = true) {
        let order = store.bubbleOrder
        for (note, frame) in zip(order, frames(count: order.count)) {
            placeBubble(note, frame, animated)
        }
    }

    private func frames(count: Int) -> [CGRect] {
        ScreenPlacement.bubbleDock(
            count: count,
            diameter: settings.size.diameter,
            corner: settings.corner,
            in: Screens.primary
        )
    }

    /// Right-click menu of a bubble.
    func menu(for note: NoteModel, open: @escaping () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(actionMenuItem("Abrir Nota", handler: open))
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
