import AppKit
import os
import SwiftUI

/// One note: its bubble (always on screen) and its card window (while open). Where both go
/// is decided by `NoteDock`; this pushes the note's changes to the store.
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let note: NoteModel
    private let store: NoteStore
    private let requestNewNote: (NoteModel) -> Void
    private let onDelete: (NoteModel) -> Void
    private let dock: NoteDock
    private let bubble = BubblePanel()
    /// Set while the dock moves the card, so that move is not taken for a resize by hand.
    private var isPlacing = false

    init(
        note: NoteModel,
        store: NoteStore,
        dock: NoteDock,
        requestNewNote: @escaping (NoteModel) -> Void,
        onDelete: @escaping (NoteModel) -> Void
    ) {
        self.note = note
        self.store = store
        self.dock = dock
        self.requestNewNote = requestNewNote
        self.onDelete = onDelete
        let window = NoteWindow(frame: CGRect(origin: .zero, size: ScreenPlacement.cardSize(note.frame.size)))
        super.init(window: window)

        window.delegate = self
        let actions = NoteActions(
            documentChanged: { [weak self] in self?.documentDidChange($0) },
            setColor: { [weak self] in self?.apply(color: $0) },
            newNote: { [weak self] in self?.newNoteBeside(nil) },
            collapse: { [weak self] in self?.collapseNote(nil) },
            delete: { [weak self] in self?.deleteNote(nil) },
            groupDrag: GroupDragActions(
                began: { [weak self] in self?.dock.beginGroupDrag() },
                moved: { [weak self] in self?.dock.dragGroup(by: $0) },
                ended: { [weak self] in self?.dock.endGroupDrag(by: $0) }
            ),
            contentHeightChanged: { [weak self] in self?.textHeightChanged($0) },
            groups: { [weak self] in self?.dock.allGroups ?? [] },
            visibleGroup: { [weak self] in self?.dock.settings.visibleGroup },
            moveToGroup: { group in dock.moveNote(note, toGroup: group) },
            moveToNewGroup: {
                guard let name = dock.askNewGroup() else { return }
                dock.moveNote(note, toGroup: name)
            },
            formatState: { [weak self] in self?.formatState() ?? FormatState() },
            format: { [weak self] in self?.format($0) ?? false }
        )
        let hostingView = NoteHostingView(rootView: NoteView(note: note, actions: actions))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        bubble.bubbleView.onClick = { [weak self] in self?.toggleOpen() }
        bubble.bubbleView.onDragBegan = { [weak self] in
            self?.bubble.setExpanded(false, animated: false)
            self?.dock.beginGroupDrag()
        }
        bubble.bubbleView.onDragged = { [weak self] in self?.dock.dragGroup(by: $0) }
        bubble.bubbleView.onDragEnded = { [weak self] in self?.dock.endGroupDrag(by: $0) }
        bubble.bubbleView.onLift = { [weak self] in
            guard let self else { return }
            // Above every card and bubble (pinned ones too) while it is carried around.
            bubble.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
            dock.beginReorder(note, panel: bubble)
        }
        bubble.bubbleView.onReorderMoved = { [weak self] in self?.dock.reorderMove(to: $0) }
        bubble.bubbleView.onReorderEnded = { [weak self] in
            self?.dock.endReorder()
            self?.applyLevel()
        }
        bubble.bubbleView.makeMenu = { [weak self] in
            guard let self else { return nil }
            return dock.menu(for: note, toggle: { [weak self] in self?.toggleOpen() })
        }
        applyColor()
        applyLevel()
        updateTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Shows the bubble and, if the note is open, its card, where the dock puts them.
    /// `inFront` puts them in front even while the app is in the background (notes arriving
    /// from another Mac), without taking focus from the app in use.
    func show(focus: Bool, inFront: Bool = false) {
        guard let window, !dock.settings.isMinimized, dock.isVisible(note) else { return }
        let placement = dock.placement(for: note)
        bubble.bubbleView.style = dock.settings.style
        bubble.bubbleView.cardsOnRight = dock.settings.corner.isLeft
        if !placement.showsBubble {
            bubble.hide(animated: false)
        } else if !bubble.isVisible {
            if !bubbleWaitsForGenie {
                bubble.show(note: note, frame: placement.bubble, isOpen: !note.isCollapsed)
            }
        } else if inFront {
            bubble.orderFrontRegardless()
        }
        guard !note.isCollapsed, let card = placement.card else { return }
        window.setFrame(card, display: false)
        if focus {
            window.makeKeyAndOrderFront(nil)
            focusText()
        } else {
            // "Regardless" also without `inFront`: while the app is not active (at launch), a
            // plain orderFront is sometimes dropped and the card never shows (as with bubbles).
            window.orderFrontRegardless()
        }
    }

    func closeWindow() {
        bubble.orderOut(nil)
        bubble.close()
        window?.orderOut(nil)
        window?.close()
    }

    /// The bubble and, while open, the card: what moves when the group is dragged.
    var groupWindows: [NSWindow] {
        guard let window, window.isVisible else { return [bubble] }
        return [bubble, window]
    }

    /// Moves the bubble and the card (when open) to where the dock puts them.
    func place(_ placement: NoteDock.Placement, animated: Bool) {
        bubble.bubbleView.style = dock.settings.style
        bubble.bubbleView.cardsOnRight = dock.settings.corner.isLeft
        bubble.setOpen(!note.isCollapsed)
        if !placement.showsBubble {
            bubble.hide(animated: animated) // Its card is open: the mini card leaves the column.
        } else if bubble.isVisible {
            if placement.movesBubble {
                bubble.move(to: placement.bubble, animated: animated)
            }
        } else if !bubbleWaitsForGenie, !dock.settings.isMinimized, dock.isVisible(note) {
            // Back in the column (a mini card whose card closed, or bubbles chosen again).
            if animated {
                bubble.fadeIn(note: note, frame: placement.bubble, isOpen: !note.isCollapsed)
            } else {
                bubble.show(note: note, frame: placement.bubble, isOpen: !note.isCollapsed)
            }
        }
        guard let window, let card = placement.card, window.isVisible, window.frame != card else { return }
        isPlacing = true
        defer { isPlacing = false }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = BubblePanel.moveDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().setFrame(card, display: true)
            }
        } else {
            window.setFrame(card, display: true)
        }
    }

    /// Clicking the bubble opens the card below the open ones, or closes it.
    func toggleOpen() {
        if note.isCollapsed {
            expand(focus: true)
        } else {
            collapse()
        }
    }

    /// Set while a closing card pours back into its place in the column: the mini card
    /// shows there only when the effect ends.
    private var bubbleWaitsForGenie = false

    /// Closes the card. It goes back into its bubble (`GenieEffect`); with mini cards, into
    /// the place where its mini card comes back.
    func collapse() {
        guard !note.isCollapsed, let window else { return }
        let picture = window.isVisible && GenieEffect.isEnabled ? GenieEffect.snapshot(of: window) : nil
        let cardFrame = window.frame
        bubbleWaitsForGenie = picture != nil && !bubble.isVisible
        store.setCollapsed(true, of: note)
        window.orderOut(nil)
        window.alphaValue = 1 // In case it was still pouring out of the bubble.
        dock.relayout()
        guard let picture else { return }
        GenieEffect.run(
            image: picture, card: cardFrame, bubble: dock.placement(for: note).bubble,
            opening: false, over: window,
            completion: { [weak self] in
                guard let self, bubbleWaitsForGenie else { return }
                bubbleWaitsForGenie = false
                let placement = dock.placement(for: note)
                guard note.isCollapsed, placement.showsBubble, !bubble.isVisible,
                      !dock.settings.isMinimized, dock.isVisible(note) else { return }
                bubble.fadeIn(note: note, frame: placement.bubble, isOpen: false)
            }
        )
    }

    /// Opens the card where the dock puts it, pouring out of its bubble (`GenieEffect`).
    func expand(focus: Bool) {
        guard note.isCollapsed else { return }
        let source = dock.placement(for: note).bubble // Before a mini card leaves the column.
        bubbleWaitsForGenie = false
        store.setCollapsed(false, of: note)
        dock.relayout()
        if focus {
            NSApp.activate()
        }
        showPouringOut(focus: focus, from: source)
    }

    /// Shows the card (and bubble) like `show(focus:)`, the card pouring out of `source`: its
    /// bubble, or for a new note with mini cards (which gets no mini card) the "+".
    func showPouringOut(focus: Bool, from source: CGRect? = nil) {
        let animate = GenieEffect.isEnabled
        if animate { window?.alphaValue = 0 }
        show(focus: focus)
        guard animate, let window else { return }
        guard window.isVisible, let picture = GenieEffect.snapshot(of: window) else {
            window.alphaValue = 1
            return
        }
        let placement = dock.placement(for: note)
        let origin = source ?? (placement.showsBubble ? placement.bubble : dock.addButton.frame)
        GenieEffect.run(
            image: picture, card: window.frame, bubble: origin,
            opening: true, over: window,
            completion: { [weak self, weak window] in
                guard let self, let window, !note.isCollapsed else { return }
                window.alphaValue = 1
            }
        )
    }

    #if DEBUG
    /// Hides the card and shows the genie frozen at `progress` (see `GenieEffect.showFrozen`).
    func debugShowGenie(progress: Double) {
        guard let window, window.isVisible, let picture = GenieEffect.snapshot(of: window) else { return }
        GenieEffect.showFrozen(
            image: picture, card: window.frame, bubble: dock.placement(for: note).bubble,
            progress: progress, over: window
        )
        window.alphaValue = 0
    }
    #endif

    // MARK: Actions (also reached from the main menu through the responder chain)

    /// Sends the note to the Trash (no confirmation: it can be restored, and ⌘Z brings it back).
    @objc func deleteNote(_ sender: Any?) {
        onDelete(note)
    }

    @objc func collapseNote(_ sender: Any?) {
        collapse()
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
        case #selector(setNoteColor(_:)):
            menuItem.state = (menuItem.representedObject as? String) == note.color.rawValue ? .on : .off
        default:
            break
        }
        return true
    }

    // MARK: NSWindowDelegate

    /// While the card is resized, the cards after it follow; at the end it snaps into place.
    func windowDidResize(_ notification: Notification) {
        guard let window, window.inLiveResize, !isPlacing else { return }
        saveSize()
        dock.relayout(animated: false, skipping: note.id)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        saveSize()
        dock.relayout()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // Chosen in the Window menu while collapsed: show it as a full note again.
        if note.isCollapsed {
            store.setCollapsed(false, of: note)
            dock.relayout(animated: false)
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
        bubble.bubbleView.update(note: note)
    }

    /// After a change from another Mac: color, pin, title and the bubble (the editor
    /// reloads by itself when `remoteRevision` changes).
    func refreshFromModel() {
        applyColor()
        applyLevel()
        updateTitle()
        bubble.bubbleView.update(note: note)
    }

    private func apply(color: NoteColor) {
        store.setColor(color, of: note)
        applyColor()
        bubble.bubbleView.update(note: note)
    }

    private func applyColor() {
        window?.backgroundColor = note.color.background
    }

    /// "Manter por cima" (for the whole app): above other windows, on every Space and over
    /// full-screen apps.
    func applyLevel() {
        guard let window else { return }
        let onTop = dock.settings.keepOnTop
        window.level = onTop ? .floating : .normal
        window.collectionBehavior = onTop
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.managed, .fullScreenNone]
        bubble.level = window.level
        bubble.collectionBehavior = onTop
            ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            : [.managed, .fullScreenNone, .ignoresCycle]
    }

    /// Bubble (and card) on screen: hidden while the group is minimized or the note's group
    /// is not the one shown.
    var isOnScreen: Bool { bubble.isVisible || window?.isVisible == true }

    func hideFromScreen() {
        bubble.orderOut(nil)
        window?.orderOut(nil)
    }

    // MARK: Format panel

    private var editor: NoteEditorTextView? {
        window?.contentView?.firstDescendant(of: NoteEditorTextView.self)
    }

    private func formatState() -> FormatState {
        guard let editor else { return FormatState() }
        return FormatState(style: editor.currentStyle, kind: editor.currentKind)
    }

    /// Applies a change from the "Aa" panel. With nothing selected it is for what is typed
    /// next: the text gets the focus back (returns `true`, so the panel closes).
    private func format(_ command: FormatCommand) -> Bool {
        guard let editor else { return false }
        switch command {
        case .bold: editor.toggleBold(nil)
        case .italic: editor.toggleItalic(nil)
        case .underline: editor.toggleUnderline(nil)
        case .bulletList: editor.toggleBulletList(nil)
        case .checklist: editor.toggleChecklist(nil)
        case .color(let color): editor.apply(color: color)
        case .font(let font): editor.apply(font: font)
        case .size(let size): editor.apply(size: size)
        }
        guard editor.selectedRange().length == 0 else { return false }
        if case .bulletList = command { return false }
        if case .checklist = command { return false }
        let typing = editor.typingAttributes
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(editor)
        editor.typingAttributes = typing // Focusing may reset them from the text.
        return true
    }

    /// Only the width is kept from a resize by hand (on this Mac): the height follows the
    /// text (`textHeightChanged`), and the dock decides where the card goes.
    private func saveSize() {
        guard let window else { return }
        store.setFrame(CGRect(x: 0, y: 0, width: window.frame.width, height: note.frame.height), of: note)
    }

    /// The card is as tall as its text (within limits); only its width can be dragged.
    private func textHeightChanged(_ textHeight: CGFloat) {
        let height = ScreenPlacement.fittedCardHeight(textHeight: textHeight, headerHeight: NoteView.headerHeight)
        lockHeight(to: height)
        guard abs(height - note.frame.height) > 0.5 else { return }
        let width = note.frame.width > 0 ? note.frame.width : ScreenPlacement.defaultCardSize.width
        store.setFrame(CGRect(x: 0, y: 0, width: width, height: height), of: note)
        // While the width is dragged, the dock leaves this card alone until the drag ends.
        if window?.inLiveResize == true {
            dock.relayout(animated: false, skipping: note.id)
        } else {
            dock.relayout(animated: false)
        }
    }

    /// Dragging the card's edges then changes only its width.
    private func lockHeight(to height: CGFloat) {
        guard let window else { return }
        window.minSize = NSSize(width: ScreenPlacement.cardMinSize.width, height: height)
        window.maxSize = NSSize(width: ScreenPlacement.cardMaxWidth, height: height)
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
