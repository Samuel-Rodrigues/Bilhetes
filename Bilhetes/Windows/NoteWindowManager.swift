import AppKit
import os

/// Creates, restores and removes the note windows.
final class NoteWindowManager {
    let store: NoteStore
    private var controllers: [UUID: NoteWindowController] = [:]

    init(store: NoteStore) {
        self.store = store
    }

    /// Opens every saved note, moving notes whose screen is gone back onto a visible screen.
    func openAll() {
        let visibleFrames = NSScreen.screens.map(\.visibleFrame)
        let fallback = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        for note in store.notes {
            let fitted = ScreenPlacement.fitted(note.frame, visibleFrames: visibleFrames, fallback: fallback)
            store.setFrame(fitted, of: note)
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

    func bringAllToFront() {
        for note in store.notes {
            controllers[note.id]?.show(focus: false)
        }
        NSApp.activate()
    }

    private func delete(_ note: NoteModel) {
        controllers.removeValue(forKey: note.id)?.closeWindow()
        store.delete(note)
    }

    private func controller(for note: NoteModel) -> NoteWindowController {
        if let existing = controllers[note.id] {
            return existing
        }
        let controller = NoteWindowController(
            note: note,
            store: store,
            requestNewNote: { [weak self] in self?.newNote(after: $0) },
            onDelete: { [weak self] in self?.delete($0) }
        )
        controllers[note.id] = controller
        return controller
    }
}
