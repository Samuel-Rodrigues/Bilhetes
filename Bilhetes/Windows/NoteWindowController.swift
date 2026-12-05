import AppKit
import os
import SwiftUI

/// One note on screen: owns its window and pushes changes to the store.
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let note: NoteModel
    private let store: NoteStore
    private let requestNewNote: (NoteModel) -> Void
    private let onDelete: (NoteModel) -> Void

    init(
        note: NoteModel,
        store: NoteStore,
        requestNewNote: @escaping (NoteModel) -> Void,
        onDelete: @escaping (NoteModel) -> Void
    ) {
        self.note = note
        self.store = store
        self.requestNewNote = requestNewNote
        self.onDelete = onDelete
        let window = NoteWindow(frame: note.frame)
        super.init(window: window)

        window.delegate = self
        let actions = NoteActions(
            textChanged: { [weak self] in self?.textDidChange($0) },
            togglePin: { [weak self] in self?.togglePin(nil) },
            setColor: { [weak self] in self?.apply(color: $0) },
            newNote: { [weak self] in self?.newNoteBeside(nil) },
            delete: { [weak self] in self?.deleteNote(nil) }
        )
        let hostingView = NoteHostingView(rootView: NoteView(note: note, actions: actions))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        applyColor()
        applyPin()
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show(focus: Bool) {
        guard let window else { return }
        if focus {
            window.makeKeyAndOrderFront(nil)
            focusText()
        } else {
            window.orderFront(nil)
        }
    }

    func closeWindow() {
        window?.orderOut(nil)
        window?.close()
    }

    // MARK: Actions (also reached from the main menu through the responder chain)

    @objc func deleteNote(_ sender: Any?) {
        if !note.isBlank {
            let alert = NSAlert()
            alert.messageText = "Excluir esta nota?"
            alert.informativeText = "“\(note.title)” será apagada. Esta ação não pode ser desfeita."
            let deleteButton = alert.addButton(withTitle: "Excluir")
            deleteButton.hasDestructiveAction = true
            alert.addButton(withTitle: "Cancelar")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        onDelete(note)
    }

    @objc func togglePin(_ sender: Any?) {
        store.setPinned(!note.isPinned, of: note)
        applyPin()
    }

    /// Menu items carry the color's raw value in `representedObject`.
    @objc func setNoteColor(_ sender: Any?) {
        guard let raw = (sender as? NSMenuItem)?.representedObject as? String,
              let color = NoteColor(rawValue: raw) else { return }
        apply(color: color)
    }

    @objc func newNoteBeside(_ sender: Any?) {
        requestNewNote(note)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(togglePin(_:)):
            menuItem.state = note.isPinned ? .on : .off
        case #selector(setNoteColor(_:)):
            menuItem.state = (menuItem.representedObject as? String) == note.color.rawValue ? .on : .off
        default:
            break
        }
        return true
    }

    // MARK: NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        saveFrame()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        saveFrame()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Typing must go to the text right away, also after ⌘` or the Window menu.
        if window?.firstResponder === window {
            focusText()
        }
    }

    // MARK: Private

    private func textDidChange(_ text: String) {
        store.setText(text, of: note)
        updateTitle()
    }

    private func apply(color: NoteColor) {
        store.setColor(color, of: note)
        applyColor()
    }

    private func applyColor() {
        window?.backgroundColor = note.color.background
    }

    /// Pinned: above other windows, on every Space and over full-screen apps.
    private func applyPin() {
        guard let window else { return }
        window.level = note.isPinned ? .floating : .normal
        window.collectionBehavior = note.isPinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.managed, .fullScreenNone]
        Log.windows.debug("Note \(self.note.id, privacy: .public) pinned: \(self.note.isPinned)")
    }

    private func saveFrame() {
        guard let window else { return }
        store.setFrame(window.frame, of: note)
    }

    private func updateTitle() {
        window?.title = note.title
    }

    private func focusText() {
        guard let window, let textView = window.contentView?.firstDescendant(of: NSTextView.self) else { return }
        window.makeFirstResponder(textView)
    }
}

/// Lets the header buttons work on the first click, even when the note is not in front.
final class NoteHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSView {
    func firstDescendant<T: NSView>(of type: T.Type) -> T? {
        for subview in subviews {
            if let match = subview as? T ?? subview.firstDescendant(of: type) {
                return match
            }
        }
        return nil
    }
}
