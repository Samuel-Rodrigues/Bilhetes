import AppKit
import os

/// Creates, restores and removes the note windows.
final class NoteWindowManager {
    let store: NoteStore
    private var controllers: [UUID: NoteWindowController] = [:]
    let dock: BubbleDock
    private lazy var trashWindow = TrashWindowController(manager: self)
    private lazy var settingsWindow = SettingsWindowController(settings: dock.settings)

    /// Undo for deletions made when no note window is left to hold it (see `AppDelegate.undo(_:)`).
    let appUndoManager = UndoManager()

    init(store: NoteStore, settings: BubbleSettings = BubbleSettings()) {
        self.store = store
        dock = BubbleDock(store: store, settings: settings)
        dock.placeBubble = { [weak self] note, frame, animated in
            self?.controllers[note.id]?.placeBubble(at: frame, animated: animated)
        }
        dock.showSettings = { [weak self] in self?.showSettings() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.fitToScreens() }
        }
    }

    /// Opens every saved note, moving notes whose screen is gone back onto a visible screen.
    func openAll() {
        for note in store.notes {
            store.setFrame(Screens.fitted(note.frame), of: note)
            controller(for: note).show(focus: false)
        }
        Log.windows.info("Opened \(self.store.notes.count) note window(s)")
    }

    /// New note cascaded from `reference` (the note whose "+" was clicked) or from the
    /// note in front.
    func newNote(after reference: NoteModel? = nil) {
        let referenceWindow = reference.flatMap { controllers[$0.id]?.window } ?? (NSApp.keyWindow as? NoteWindow)
        let keyFrame = referenceWindow?.frame
        let screen = referenceWindow?.screen ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = ScreenPlacement.newNoteFrame(
            after: keyFrame,
            visibleFrame: visibleFrame,
            existing: store.notes.map(\.frame)
        )
        let note = store.createNote(frame: frame)
        NSApp.activate()
        controller(for: note).show(focus: true)
    }

    func collapseAll() {
        for note in store.notes {
            controllers[note.id]?.collapse()
        }
    }

    func expandAll() {
        for note in store.notes where note.isCollapsed {
            controllers[note.id]?.expand(focus: false)
        }
        NSApp.activate()
    }

    private func fitToScreens() {
        Log.windows.info("Screens changed: fitting notes")
        for controller in controllers.values {
            controller.fitToScreens()
        }
        dock.bubblesChanged(animated: false)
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
        dock.bubblesChanged()
        guard moved else { return }
        Log.store.info("Note moved to the Trash")
        let undoManager = given ?? undoManagerAfterDeletion()
        undoManager.registerUndo(withTarget: self) { manager in
            manager.restore(note, undoManager: undoManager)
        }
        undoManager.setActionName("Excluir Nota")
    }

    /// Brings a note back from the Trash, expanded and in front, where it was (fitted to the screens).
    func restore(_ note: NoteModel, undoManager: UndoManager? = nil) {
        guard store.restore(note) else { return }
        store.setFrame(Screens.fitted(note.frame), of: note)
        NSApp.activate()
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
        dock.bubblesChanged()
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
                    place(note)
                    controller(for: note).show(focus: false, inFront: true)
                }
            case .updated(let note, let wasInTrash):
                if note.deletedAt != nil {
                    controllers.removeValue(forKey: note.id)?.closeWindow()
                } else if wasInTrash {
                    place(note)
                    controller(for: note).show(focus: false, inFront: true)
                } else {
                    controllers[note.id]?.refreshFromModel()
                }
            case .removed(let note):
                controllers.removeValue(forKey: note.id)?.closeWindow()
            }
        }
        dock.bubblesChanged()
    }

    /// Notes that arrive from another Mac have no frame here yet: cascade them on the main screen.
    private func place(_ note: NoteModel) {
        if note.frame == .zero {
            let frame = ScreenPlacement.newNoteFrame(
                after: nil,
                visibleFrame: Screens.fallback,
                existing: store.notes.filter { $0.id != note.id }.map(\.frame)
            )
            store.setFrame(frame, of: note)
        } else {
            store.setFrame(Screens.fitted(note.frame), of: note)
        }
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
