import AppKit
import os

/// Regular Dock app: the Dock icon and the main menu are how notes are created and shown.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var manager: NoteWindowManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Alerts showed the generic icon on macOS 26 even with AppIcon in the bundle.
        if let icon = NSImage(named: "AppIcon") {
            NSApp.applicationIconImage = icon
        }
        NSApp.mainMenu = MainMenu.make()
        NSApp.windowsMenu = NSApp.mainMenu?.item(withTitle: MainMenu.windowMenuTitle)?.submenu

        let store = NoteStore(persistence: Self.persistence())
        let manager = NoteWindowManager(store: store)
        self.manager = manager
        manager.openAll()
        Task {
            let result = await CloudProbe.check()
            Log.sync.info("\(result.message, privacy: .public)")
        }
        NSApp.registerForRemoteNotifications()
        if store.notes.isEmpty {
            manager.newNote()
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Log.sync.info("Registered for push (\(deviceToken.count) byte token)")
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

    func applicationWillTerminate(_ notification: Notification) {
        manager?.store.saveNow()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    @objc func newNote(_ sender: Any?) {
        manager?.newNote()
    }

    @objc func showTrash(_ sender: Any?) {
        manager?.showTrash()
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
        case #selector(toggleOpenAtLogin(_:)):
            menuItem.state = LoginItem.isEnabled ? .on : .off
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

    private static func persistence() -> NotePersistence {
        #if DEBUG
        // `open Bilhetes.app --args -debugStoreDirectory /some/folder` keeps the real notes untouched.
        if let path = UserDefaults.standard.string(forKey: "debugStoreDirectory") {
            Log.app.info("Using debug store directory \(path, privacy: .public)")
            return NotePersistence(directory: URL(fileURLWithPath: path, isDirectory: true))
        }
        #endif
        return .standard()
    }
}
