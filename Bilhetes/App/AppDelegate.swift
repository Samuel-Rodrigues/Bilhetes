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
        if store.notes.isEmpty {
            manager.newNote()
        }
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

    @objc func toggleOpenAtLogin(_ sender: Any?) {
        LoginItem.toggle()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleOpenAtLogin(_:)) {
            menuItem.state = LoginItem.isEnabled ? .on : .off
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
