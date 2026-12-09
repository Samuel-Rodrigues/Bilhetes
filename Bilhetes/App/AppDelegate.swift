import AppKit
import CloudKit
import os

/// Regular Dock app: the Dock icon and the main menu are how notes are created and shown.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var manager: NoteWindowManager?
    private var spotlight: SpotlightIndexer?
    private var sync: CloudSync?
    private var updates: UpdateChecker?
    private var lastActivationSync = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Always light (decision of 08/12/2026): sticky notes in their pastel colors, also
        // when the Mac is in dark mode. Set before any window exists.
        NSApp.appearance = NSAppearance(named: .aqua)
        // Alerts showed the generic icon on macOS 26 even with AppIcon in the bundle.
        if let icon = NSImage(named: "AppIcon") {
            NSApp.applicationIconImage = icon
        }
        NSApp.mainMenu = MainMenu.make()
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTitle: MainMenu.windowMenuTitle)?.submenu
        NSApp.helpMenu = NSApp.mainMenu?.item(withTitle: MainMenu.helpMenuTitle)?.submenu

        let persistence = SyncSetup.persistence
        let store = NoteStore(persistence: persistence)
        let manager = NoteWindowManager(store: store)
        self.manager = manager
        manager.openAll()
        let spotlight = SpotlightIndexer(store: store)
        self.spotlight = spotlight
        store.onSaved = { [weak spotlight] in spotlight?.scheduleUpdate() }
        spotlight.scheduleUpdate()
        #if DEBUG
        // `-debugShowSettings YES` opens Ajustes at launch, to check the window.
        if UserDefaults.standard.bool(forKey: "debugShowSettings") {
            manager.showSettings()
        }
        // `-debugGenieProgress <0…1>` freezes the open/close effect over the first open card.
        if UserDefaults.standard.object(forKey: "debugGenieProgress") != nil {
            let progress = UserDefaults.standard.double(forKey: "debugGenieProgress")
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                manager.debugShowGenie(progress: progress)
            }
        }
        // `-debugFoldDemo YES` folds and opens the group a few times (pointer-free check of
        // `GatherEffect`): folds at 2 s, opens at 4 s, and so on.
        if UserDefaults.standard.bool(forKey: "debugFoldDemo") {
            Task {
                for _ in 0..<3 {
                    try? await Task.sleep(for: .seconds(2))
                    manager.dock.settings.isAutoRetracted = true
                    try? await Task.sleep(for: .seconds(2))
                    manager.dock.settings.isAutoRetracted = false
                }
            }
        }
        // `-debugShowSearch YES` opens the search panel at launch.
        if UserDefaults.standard.bool(forKey: "debugShowSearch") {
            manager.showSearch()
        }
        #endif
        if let zone = SyncSetup.syncZoneName {
            let sync = CloudSync(store: store, zoneName: zone, directory: persistence.directory)
            sync.onRemoteChanges = { [weak manager] changes in
                manager?.applyRemote(changes)
            }
            sync.onStatusChange = { status in
                MainMenu.syncStatusItem?.title = status.menuTitle
            }
            self.sync = sync
            sync.start()
            NSApp.registerForRemoteNotifications()
            Log.sync.info("Sync on, zone \(zone, privacy: .public)")
        } else {
            MainMenu.syncStatusItem?.title = "Sincronização: desligada neste teste"
            Log.sync.info("Sync off for this run")
        }
        let updates = UpdateChecker(settings: manager.dock.settings)
        self.updates = updates
        Task {
            try? await Task.sleep(for: .seconds(11))
            updates.checkIfDue()
        }
        if store.notes.isEmpty {
            createFirstNoteUnlessSyncBringsSome(store: store, manager: manager)
        } else {
            // Someone who already has notes does not need the welcome note.
            UserDefaults.standard.set(true, forKey: WelcomeNote.shownKey)
        }
    }

    /// On a Mac with no notes (e.g. the app was just copied here) the notes may be on
    /// their way from iCloud: wait for the first sync (at most a few seconds) and create
    /// a note only if there is still none: the welcome note the first time, then a blank one.
    private func createFirstNoteUnlessSyncBringsSome(store: NoteStore, manager: NoteWindowManager) {
        let createFirst = {
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: WelcomeNote.shownKey) {
                manager.newNote()
            } else {
                defaults.set(true, forKey: WelcomeNote.shownKey)
                manager.newNote(document: WelcomeNote.document)
            }
        }
        guard let sync else {
            createFirst()
            return
        }
        var decided = false
        let decide = {
            guard !decided else { return }
            decided = true
            if store.notes.isEmpty {
                createFirst()
            } else {
                UserDefaults.standard.set(true, forKey: WelcomeNote.shownKey)
            }
        }
        sync.onFirstSyncFinished = decide
        Task {
            try? await Task.sleep(for: .seconds(8))
            decide()
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Log.sync.info("Registered for push (\(deviceToken.count) byte token)")
    }

    /// iCloud says something changed on another Mac: fetch it now.
    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        guard let sync, CKNotification(fromRemoteNotificationDictionary: userInfo) != nil else { return }
        Log.sync.info("Push received: fetching changes")
        Task { await sync.syncNow() }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Log.sync.error("Push registration failed: \(error.localizedDescription, privacy: .public)")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Dock icon clicked: bring the notes back, or create one if there is none.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let manager, !flag else { return true }
        if manager.store.notes.isEmpty {
            manager.newNote()
        } else {
            manager.bringAllToFront()
        }
        return false
    }

    /// Coming back to the app is a good moment to pick up changes from the other Mac.
    func applicationDidBecomeActive(_ notification: Notification) {
        updates?.checkIfDue()
        guard let sync, Date.now.timeIntervalSince(lastActivationSync) > 15 else { return }
        lastActivationSync = .now
        Task { await sync.syncNow() }
    }

    @objc func syncNow(_ sender: Any?) {
        guard let sync else { return }
        lastActivationSync = .now
        Task { await sync.syncNow() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        manager?.store.saveNow()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    @objc func newNote(_ sender: Any?) {
        manager?.newNote()
    }

    @objc func checkForUpdates(_ sender: Any?) {
        updates?.checkNow()
    }

    // MARK: Ajuda

    @objc func showWelcomeNote(_ sender: Any?) {
        manager?.newNote(document: WelcomeNote.document)
    }

    @objc func openGuide(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.guide)
    }

    @objc func openReleases(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.releases)
    }

    @objc func reportProblem(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.newIssue)
    }

    @objc func openRepository(_ sender: Any?) {
        NSWorkspace.shared.open(AppLinks.repository)
    }

    @objc func showTrash(_ sender: Any?) {
        manager?.showTrash()
    }

    @objc func showAsBubbles(_ sender: Any?) {
        manager?.dock.settings.style = .bubbles
    }

    @objc func showAsMiniCards(_ sender: Any?) {
        manager?.dock.settings.style = .miniCards
    }

    @objc func toggleKeepOnTop(_ sender: Any?) {
        guard let settings = manager?.dock.settings else { return }
        settings.keepOnTop.toggle()
    }

    @objc func toggleMinimized(_ sender: Any?) {
        manager?.toggleGroup()
    }

    /// A note picked in the Mac's Spotlight: show its card.
    func application(
        _ application: NSApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        guard let id = SpotlightIndexer.noteID(in: userActivity) else { return false }
        manager?.openNote(id: id)
        return true
    }

    @objc func showSearch(_ sender: Any?) {
        manager?.showSearch()
    }

    @objc func showSettings(_ sender: Any?) {
        manager?.showSettings()
    }

    /// Reached only when no window handles Undo: undoes a deletion made with no note left.
    @objc func undo(_ sender: Any?) {
        manager?.appUndoManager.undo()
    }

    @objc func redo(_ sender: Any?) {
        manager?.appUndoManager.redo()
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Nova Nota", action: #selector(newNote(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Lixeira", action: #selector(showTrash(_:)), keyEquivalent: ""))
        return menu
    }

    @objc func toggleOpenAtLogin(_ sender: Any?) {
        LoginItem.toggle()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(syncNow(_:)):
            return sync != nil
        case #selector(toggleOpenAtLogin(_:)):
            menuItem.state = LoginItem.isEnabled ? .on : .off
        case #selector(showAsBubbles(_:)):
            menuItem.state = manager?.dock.settings.style == .bubbles ? .on : .off
        case #selector(showAsMiniCards(_:)):
            menuItem.state = manager?.dock.settings.style == .miniCards ? .on : .off
        case #selector(toggleKeepOnTop(_:)):
            menuItem.state = manager?.dock.settings.keepOnTop == true ? .on : .off
        case #selector(toggleMinimized(_:)):
            menuItem.title = manager?.dock.settings.showsSingleBubble == true ? "Mostrar Bilhetes" : "Minimizar Bilhetes"
        case #selector(undo(_:)):
            guard let undoManager = manager?.appUndoManager else { return false }
            menuItem.title = undoManager.undoMenuItemTitle
            return undoManager.canUndo
        case #selector(redo(_:)):
            guard let undoManager = manager?.appUndoManager else { return false }
            menuItem.title = undoManager.redoMenuItemTitle
            return undoManager.canRedo
        default:
            break
        }
        return true
    }

    @objc func collapseAllNotes(_ sender: Any?) {
        manager?.collapseAll()
    }

    @objc func expandAllNotes(_ sender: Any?) {
        manager?.expandAll()
    }

    @objc func bringAllNotesToFront(_ sender: Any?) {
        manager?.bringAllToFront()
    }

}
