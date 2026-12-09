import AppKit
import os

/// Creates, restores and removes the notes' bubbles and cards (placed by `NoteDock`).
final class NoteWindowManager {
    let store: NoteStore
    private var controllers: [UUID: NoteWindowController] = [:]
    let dock: NoteDock
    private lazy var trashWindow = TrashWindowController(manager: self)
    private lazy var settingsWindow = SettingsWindowController(
        settings: dock.settings,
        groups: GroupActions(
            all: { [weak self] in self?.dock.allGroups ?? [] },
            count: { [weak self] group in
                self?.store.notes.filter { NoteGroups.same($0.group, group) }.count ?? 0
            },
            create: { [weak self] in
                guard let self, let name = dock.askNewGroup() else { return }
                dock.settings.visibleGroup = name
            },
            rename: { [weak self] in self?.renameGroup($0) },
            delete: { [weak self] in self?.deleteGroup($0) }
        )
    )
    private lazy var searchWindow = SearchWindowController(store: store) { [weak self] id in
        self?.openNote(id: id)
    }

    /// Folds the group into its bubble when the pointer leaves (pin off).
    let autoRetract: AutoRetract
    private lazy var retractHint = RetractHintPanel()
    /// Whether only the single bubble was on screen at the last `applyWindowState`.
    private var showedSingleBubble: Bool

    /// Undo for deletions made when no note window is left to hold it (see `AppDelegate.undo(_:)`).
    let appUndoManager = UndoManager()

    init(store: NoteStore, settings: BubbleSettings = BubbleSettings()) {
        self.store = store
        dock = NoteDock(store: store, settings: settings)
        autoRetract = AutoRetract(settings: settings)
        showedSingleBubble = settings.showsSingleBubble
        dock.place = { [weak self] note, placement, animated in
            self?.controllers[note.id]?.place(placement, animated: animated)
        }
        dock.showSettings = { [weak self] in self?.showSettings() }
        dock.closeAllCards = { [weak self] in self?.collapseAll() }
        dock.newNote = { [weak self] in self?.newNote() }
        dock.showSearch = { [weak self] in self?.showSearch() }
        dock.moveNoteToGroup = { [weak self] note, group in
            guard let self else { return }
            store.setGroup(group, of: note)
            // Created on this Mac: no longer only local once a note is in it.
            if let group {
                dock.settings.localGroups.removeAll { NoteGroups.same($0, group) }
            }
            applyWindowState() // Moved out of the group shown: it leaves the screen.
            dock.relayout()
        }
        dock.onSettingsChange = { [weak self] in self?.applyWindowState() }
        dock.restoreGroup = { [weak self] in self?.showGroup() }
        dock.singleBubbleHover = { [weak self] in self?.autoRetract.singleBubbleHover($0) }
        autoRetract.isInteracting = { [weak self] in self?.dock.isInteracting ?? false }
        autoRetract.singleBubbleFrame = { [weak self] in self?.dock.singleBubbleFrame ?? .zero }
        autoRetract.groupArea = { [weak self] in
            guard let self else { return .null }
            let windows = [dock.bar, dock.addButton] + controllers.values.flatMap(\.groupWindows)
            return windows.filter(\.isVisible).reduce(CGRect.null) { $0.union($1.frame) }
        }
        autoRetract.didRetract = { [weak self] in
            guard let self else { return }
            retractHint.showOnce(beside: dock.singleBubbleFrame)
        }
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

    /// Shows every saved note: all the bubbles and the cards that were open (or only the
    /// minimized group's bubble, if it was left minimized).
    func openAll() {
        for note in store.notes {
            controller(for: note).show(focus: false)
        }
        dock.relayout(animated: false)
        applyGlobalShortcuts()
        autoRetract.start()
        Log.windows.info("Opened \(self.store.notes.count) note window(s)")
    }

    /// New note: its bubble goes first, and its card at the top of the open cards.
    /// `reference` is the note whose "+" was clicked (the place no longer depends on it).
    /// `document` fills the note before its card opens (the welcome note).
    func newNote(after reference: NoteModel? = nil, document: NoteDocument? = nil) {
        showGroup()
        // A new note goes into the group being shown.
        let note = store.createNote(
            frame: CGRect(origin: .zero, size: ScreenPlacement.defaultCardSize),
            group: dock.settings.visibleGroup
        )
        if let document {
            store.setDocument(document, of: note)
        }
        NSApp.activate()
        dock.relayout()
        controller(for: note).showPouringOut(focus: true)
    }

    #if DEBUG
    func debugShowGenie(progress: Double) {
        guard let note = dock.visibleOrder.first(where: { !$0.isCollapsed }) else { return }
        controllers[note.id]?.debugShowGenie(progress: progress)
    }
    #endif

    func collapseAll() {
        for note in store.notes where dock.isVisible(note) {
            controllers[note.id]?.collapse()
        }
    }

    func expandAll() {
        for note in dock.visibleOrder where note.isCollapsed {
            controllers[note.id]?.expand(focus: false)
        }
        NSApp.activate()
    }

    private func fitToScreens() {
        Log.windows.info("Screens changed: placing the notes again")
        dock.relayout(animated: false)
    }

    func bringAllToFront() {
        showGroup()
        for note in store.notes where dock.isVisible(note) {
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
        showGroup()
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
                    if dock.isVisible(note) { showGroup() }
                    giveCardSize(note)
                    dock.relayout()
                    controller(for: note).show(focus: false, inFront: true)
                }
            case .updated(let note, let wasInTrash):
                if note.deletedAt != nil {
                    controllers.removeValue(forKey: note.id)?.closeWindow()
                } else if wasInTrash {
                    if dock.isVisible(note) { showGroup() }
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
        applyWindowState() // A note may have moved to another group.
        dock.relayout()
    }

    // MARK: Whole app: minimized group, keep on top

    /// Brings a minimized or folded group back (a new or restored note must be seen, or the
    /// user asked for it): it stays open until the pointer has been over it.
    private func showGroup() {
        autoRetract.openedByHand()
        dock.settings.showGroup()
    }

    /// Whether ⌃⌥N / ⌃⌥B are registered right now.
    private var shortcutsRegistered = false

    /// Registers or removes the shortcuts that work from any app, following the settings.
    func applyGlobalShortcuts() {
        let wanted = dock.settings.globalShortcuts // (Tests never get here: the test host opens no notes.)
        guard wanted != shortcutsRegistered else { return }
        shortcutsRegistered = wanted
        guard wanted else {
            GlobalHotKeys.unregisterAll()
            return
        }
        GlobalHotKeys.register([
            (GlobalHotKeys.newNote, { [weak self] in self?.newNote() }),
            (GlobalHotKeys.toggleGroup, { [weak self] in self?.toggleGroup() }),
        ])
    }

    /// ⌃⌥B (and Janela › Minimizar/Mostrar): minimizes the group, or brings it back (in
    /// front), also when it folded by itself.
    func toggleGroup() {
        if dock.settings.showsSingleBubble {
            bringAllToFront()
        } else {
            dock.settings.isMinimized = true
        }
    }

    /// After a settings change (or a note changing group): levels for "keep on top", and
    /// which notes are on screen: none while the group is minimized, otherwise those of the
    /// group shown.
    func applyWindowState() {
        applyGlobalShortcuts()
        autoRetract.update()
        for controller in controllers.values {
            controller.applyLevel()
        }
        let single = dock.settings.showsSingleBubble
        let animates = GatherEffect.isEnabled && !controllers.isEmpty
        let folding = single && !showedSingleBubble
        let unfolding = !single && showedSingleBubble
        showedSingleBubble = single
        if !single {
            retractHint.dismiss()
        }
        if folding || unfolding {
            GatherEffect.finishActive() // The pointer came back mid-way: start from the end of it.
        }
        // Folding: pictures of what leaves fly into the bubble. They are on screen before the
        // real windows go, so nothing blinks.
        var leaving: [GatherEffect.Piece] = []
        var hiding: [NoteWindowController] = []
        if folding, animates, dock.addButton.isVisible, let piece = GatherEffect.piece(of: dock.addButton) {
            leaving.append(piece)
        }
        var arriving: [NSWindow] = []
        for note in store.bubbleOrder {
            guard let controller = controllers[note.id] else { continue }
            let belongs = !single && dock.isVisible(note)
            if belongs, !controller.isOnScreen {
                if unfolding, animates {
                    controller.allWindows.forEach { $0.alphaValue = 0 }
                }
                controller.show(focus: false, inFront: true)
                if unfolding, animates {
                    arriving += controller.groupWindows
                }
            } else if !belongs, controller.isOnScreen {
                if folding, animates {
                    leaving += controller.groupWindows.compactMap(GatherEffect.piece(of:))
                }
                hiding.append(controller)
            }
        }
        if folding, !leaving.isEmpty {
            GatherEffect.run(leaving, bubble: dock.singleBubbleFrame, gathering: true) {}
        }
        hiding.forEach { $0.hideFromScreen() }
        if unfolding {
            dock.bar.orderFrontRegardless() // In front of other apps' windows, like the rest.
            if animates {
                spreadOut(arriving)
            }
        }
    }

    /// Opening the folded group: everything grows out of the bubble. Waits for the relayout
    /// that follows (it places the "+"); the windows stay invisible until the effect ends.
    private func spreadOut(_ windows: [NSWindow]) {
        let add = dock.addButton
        add.alphaValue = 0
        let bubble = dock.singleBubbleFrame
        Task { @MainActor [weak self] in
            guard let self, !dock.settings.showsSingleBubble else {
                (windows + [add]).forEach { $0.alphaValue = 1 }
                return
            }
            let shown = windows + (add.isVisible ? [add] : [])
            let pieces = shown.filter(\.isVisible).compactMap(GatherEffect.piece(of:))
            GatherEffect.run(pieces, bubble: bubble, gathering: false) {
                shown.forEach { $0.alphaValue = 1 }
            }
        }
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

    func showSearch() {
        searchWindow.show()
    }

    /// Shows a note's card, in front and ready to type (from search or Spotlight). A note of
    /// a group that is not shown switches this Mac to that group (no group: Todos).
    func openNote(id: UUID) {
        guard let note = store.note(id: id) else { return }
        if !dock.isVisible(note) {
            dock.settings.visibleGroup = note.group
        }
        showGroup()
        let controller = controller(for: note)
        if note.isCollapsed {
            controller.expand(focus: true)
        } else {
            NSApp.activate()
            controller.show(focus: true)
        }
    }

    /// Renames a group everywhere (its notes sync; the group shown follows).
    func renameGroup(_ group: String) {
        guard let name = GroupPrompt.askName(
            title: "Renomear grupo",
            message: "As notas do grupo mudam de grupo também nos seus outros Macs.",
            button: "Renomear",
            initial: group
        ), !NoteGroups.same(name, group) || name != group else { return }
        let settings = dock.settings
        store.renameGroup(group, to: name)
        settings.localGroups = NoteGroups.sorted(settings.localGroups.map { NoteGroups.same($0, group) ? name : $0 })
        if NoteGroups.same(settings.visibleGroup, group) {
            settings.visibleGroup = name
        }
        applyWindowState()
        dock.relayout()
    }

    /// Deletes a group after asking; its notes stay, without a group.
    func deleteGroup(_ group: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Apagar o grupo “\(group)”?"
        alert.informativeText = "As notas não são apagadas: ficam sem grupo (aparecem em Todos)."
        alert.addButton(withTitle: "Apagar Grupo")
        alert.addButton(withTitle: "Cancelar")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let settings = dock.settings
        store.removeGroup(group)
        settings.localGroups.removeAll { NoteGroups.same($0, group) }
        if NoteGroups.same(settings.visibleGroup, group) {
            settings.visibleGroup = nil
        }
        applyWindowState()
        dock.relayout()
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
