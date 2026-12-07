import AppKit
import os
import SwiftUI

/// One note on screen: owns its window and pushes changes to the store.
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let note: NoteModel
    private let store: NoteStore
    private let requestNewNote: (NoteModel) -> Void
    private let onDelete: (NoteModel) -> Void
    private let bubble = BubblePanel()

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
            documentChanged: { [weak self] in self?.documentDidChange($0) },
            togglePin: { [weak self] in self?.togglePin(nil) },
            setColor: { [weak self] in self?.apply(color: $0) },
            newNote: { [weak self] in self?.newNoteBeside(nil) },
            collapse: { [weak self] in self?.collapseNote(nil) },
            delete: { [weak self] in self?.deleteNote(nil) }
        )
        let hostingView = NoteHostingView(rootView: NoteView(note: note, actions: actions))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        bubble.bubbleView.onClick = { [weak self] in self?.expand(focus: true) }
        bubble.bubbleView.onMoved = { [weak self] in self?.bubbleMoved(to: $0) }
        applyColor()
        applyPin()
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows the note as it was left: the full note, or its bubble.
    /// `inFront` puts the window in front even while the app is in the background (notes
    /// arriving from another Mac), without taking focus from the app in use.
    func show(focus: Bool, inFront: Bool = false) {
        guard let window else { return }
        if note.isCollapsed {
            showBubble(inFront: inFront)
            return
        }
        if focus {
            window.makeKeyAndOrderFront(nil)
            focusText()
        } else if inFront {
            window.orderFrontRegardless()
        } else {
            window.orderFront(nil)
        }
    }

    func closeWindow() {
        bubble.orderOut(nil)
        bubble.close()
        window?.orderOut(nil)
        window?.close()
    }

    /// Re-fits whatever is on screen after a display was added, removed or rearranged.
    func fitToScreens() {
        if note.isCollapsed {
            bubble.setExpanded(false, animated: false)
            bubble.setFrame(Screens.fitted(bubble.circleFrame), display: true)
        } else if let window {
            window.setFrame(Screens.fitted(window.frame), display: true)
        }
    }

    func collapse() {
        guard !note.isCollapsed, let window else { return }
        saveFrame()
        store.setCollapsed(true, of: note)
        window.orderOut(nil)
        showBubble()
    }

    /// Opens the note from its bubble, sharing the bubble's corner (see `ScreenPlacement.Side`).
    func expand(focus: Bool) {
        guard note.isCollapsed, let window else { return }
        let bubbleFrame = bubble.circleFrame
        let frame = ScreenPlacement.expandedFrame(
            noteSize: note.frame.size,
            bubble: bubbleFrame,
            in: Screens.visibleFrame(for: bubbleFrame)
        )
        store.setCollapsed(false, of: note)
        bubble.orderOut(nil)
        window.setFrame(frame, display: false)
        saveFrame()
        if focus {
            NSApp.activate()
        }
        show(focus: focus)
    }

    // MARK: Actions (also reached from the main menu through the responder chain)

    /// Sends the note to the Trash (no confirmation: it can be restored, and ⌘Z brings it back).
    @objc func deleteNote(_ sender: Any?) {
        onDelete(note)
    }

    @objc func collapseNote(_ sender: Any?) {
        collapse()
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
        // Chosen in the Window menu while collapsed: show it as a full note again.
        if note.isCollapsed {
            store.setCollapsed(false, of: note)
            bubble.orderOut(nil)
        }
        // Typing must go to the text right away, also after ⌘` or the Window menu.
        if window?.firstResponder === window {
            focusText()
        }
    }

    // MARK: Private

    private func documentDidChange(_ document: NoteDocument) {
        store.setDocument(document, of: note)
        updateTitle()
    }

    /// After a change from another Mac: color, pin, title and the bubble (the editor
    /// reloads by itself when `remoteRevision` changes).
    func refreshFromModel() {
        applyColor()
        applyPin()
        updateTitle()
        if note.isCollapsed {
            bubble.bubbleView.update(note: note)
        }
    }

    private func showBubble(inFront: Bool = false) {
        let frame: CGRect
        if let origin = note.bubbleOrigin {
            let size = ScreenPlacement.bubbleDiameter
            frame = Screens.fitted(CGRect(origin: origin, size: CGSize(width: size, height: size)))
        } else {
            frame = ScreenPlacement.bubbleFrame(forNote: note.frame, in: Screens.visibleFrame(for: note.frame))
        }
        bubble.show(note: note, frame: frame, inFront: inFront)
    }

    private func bubbleMoved(to frame: CGRect) {
        let fitted = Screens.fitted(frame)
        if fitted != frame {
            bubble.setFrame(fitted, display: true)
        }
        store.setBubbleOrigin(fitted.origin, of: note)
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
        bubble.level = window.level
        bubble.collectionBehavior = note.isPinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            : [.managed, .fullScreenNone, .ignoresCycle]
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
