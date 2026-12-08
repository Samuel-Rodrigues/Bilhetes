import AppKit
import os

/// Creates, restores and removes the notes' bubbles and cards (placed by `NoteDock`).
final class NoteWindowManager {
    let store: NoteStore
    private var controllers: [UUID: NoteWindowController] = [:]
    let dock: NoteDock
    private lazy var trashWindow = TrashWindowController(manager: self)
    private lazy var settingsWindow = SettingsWindowController(settings: dock.settings)

    /// Undo for deletions made when no note window is left to hold it (see `AppDelegate.undo(_:)`).
    let appUndoManager = UndoManager()

    init(store: NoteStore, settings: BubbleSettings = BubbleSettings()) {
        self.store = store
        dock = NoteDock(store: store, settings: settings)
        dock.place = { [weak self] note, placement, animated in
            self?.controllers[note.id]?.place(placement, animated: animated)
        }
        dock.showSettings = { [weak self] in self?.showSettings() }
        dock.groupWindows = { [weak self] in
            self?.controllers.values.flatMap(\.groupWindows) ?? []
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.fitToScreens() }
        }
    }

    /// Shows every saved note: all the bubbles and the cards that were open.
    func openAll() {
        for note in store.notes {
            controller(for: note).show(focus: false)
        }
        Log.windows.info("Opened \(self.store.notes.count) note window(s)")
    }

    /// New note: its bubble goes at the end of the bubbles and its card below the open cards.
    /// `reference` is the note whose "+" was clicked (the place no longer depends on it).
    func newNote(after reference: NoteModel? = nil) {
        let note = store.createNote(frame: CGRect(origin: .zero, size: ScreenPlacement.defaultCardSize))
        NSApp.activate()
        controller(for: note).show(focus: true)
        dock.relayout()
    }

    func collapseAll() {
        for note in store.notes {
            controllers[note.id]?.collapse()
        }
    }

    func expandAll() {
        for note in store.bubbleOrder where note.isCollapsed {
            controllers[note.id]?.expand(focus: false)
        }
        NSApp.activate()
    }

    private func fitToScreens() {
        Log.windows.info("Screens changed: placing the notes again")
        dock.relayout(animated: false)
    }

    func bringAllToFront() {
        for note in store.notes {
            controllers[note.id]?.show(focus: false)
        }
        NSApp.activate()
    }

    /// Sends a note to the Trash (blank notes are deleted) and registers ⌘Z to bring it back,
    /// in the undo manager of the note window that comes to the front.
    func delete(_ note: NoteModel, undoManager given: UndoManager? = nil) {
        controllers.removeValue(forKey: note.id)?.closeWindow()
        let moved = store.moveToTrash(note)
        dock.relayout()
        guard moved else { return }
        Log.store.info("Note moved to the Trash")
        let undoManager = given ?? undoManagerAfterDeletion()
        undoManager.registerUndo(withTarget: self) { manager in
            manager.restore(note, undoManager: undoManager)
        }
        undoManager.setActionName("Excluir Nota")
    }

    /// Brings a note back from the Trash: its bubble returns to its place and its card opens
    /// below the open ones, in front.
    func restore(_ note: NoteModel, undoManager: UndoManager? = nil) {
        guard store.restore(note) else { return }
        NSApp.activate()
        dock.relayout()
        controller(for: note).show(focus: true)
        if let undoManager {
            undoManager.registerUndo(withTarget: self) { manager in
                manager.delete(note, undoManager: undoManager)
            }
            undoManager.setActionName("Excluir Nota")
        }
    }

    func deletePermanently(_ note: NoteModel) {
        controllers.removeValue(forKey: note.id)?.closeWindow()
        store.deletePermanently(note)
        dock.relayout()
    }

    func emptyTrash() {
        store.emptyTrash()
    }

    /// Puts changes from another Mac on screen.
    func applyRemote(_ changes: [RemoteChange]) {
        for change in changes {
            switch change {
            case .inserted(let note):
                if note.deletedAt == nil {
                    giveCardSize(note)
                    dock.relayout()
                    controller(for: note).show(focus: false, inFront: true)
                }
            case .updated(let note, let wasInTrash):
                if note.deletedAt != nil {
                    controllers.removeValue(forKey: note.id)?.closeWindow()
                } else if wasInTrash {
                    giveCardSize(note)
                    dock.relayout()
                    controller(for: note).show(focus: false, inFront: true)
                } else {
                    controllers[note.id]?.refreshFromModel()
                }
            case .removed(let note):
                controllers.removeValue(forKey: note.id)?.closeWindow()
            }
        }
        dock.relayout()
    }

    /// Notes that arrive from another Mac have no card size here yet (sizes stay on each Mac).
    private func giveCardSize(_ note: NoteModel) {
        guard note.frame.height <= 0 else { return }
        store.setFrame(
            CGRect(origin: .zero, size: ScreenPlacement.defaultCardSize),
            of: note
        )
    }

    func showTrash() {
        trashWindow.show()
    }

    func showSettings() {
        settingsWindow.show()
    }

    private func undoManagerAfterDeletion() -> UndoManager {
        let next = NSApp.orderedWindows.first { $0 is NoteWindow && $0.isVisible }
        next?.makeKey()
        return next?.undoManager ?? appUndoManager
    }

    private func controller(for note: NoteModel) -> NoteWindowController {
        if let existing = controllers[note.id] {
            return existing
        }
        let controller = NoteWindowController(
            note: note,
            store: store,
            dock: dock,
            requestNewNote: { [weak self] in self?.newNote(after: $0) },
            onDelete: { [weak self] in self?.delete($0) }
        )
        controllers[note.id] = controller
        return controller
    }
}
