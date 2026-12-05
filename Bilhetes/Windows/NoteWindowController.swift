import AppKit
import os
import SwiftUI
import os

/// One note on screen: owns its window and pushes text and frame changes to the store.
final class NoteWindowController: NSWindowController, NSWindowDelegate {
    let note: NoteModel
    private let store: NoteStore
    private let onDelete: (NoteModel) -> Void

    init(note: NoteModel, store: NoteStore, onDelete: @escaping (NoteModel) -> Void) {
        self.note = note
        self.store = store
        self.onDelete = onDelete
        let window = NoteWindow(frame: note.frame)
        super.init(window: window)

        window.delegate = self
        window.backgroundColor = note.color.background
        let rootView = NoteView(note: note) { [weak self] text in
            self?.textDidChange(text)
        }
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        window.contentView = hostingView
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

    // MARK: Actions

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
