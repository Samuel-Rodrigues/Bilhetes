import AppKit
import Carbon
import os

/// System-wide keyboard shortcuts that work from any app (Carbon hot keys: no permission
/// needed, unlike watching every key press). If another app already took a combination,
/// registering it fails and only that shortcut is missing.
enum GlobalHotKeys {
    struct Shortcut {
        let keyCode: UInt32
        let modifiers: UInt32
        /// As shown in menus and in Ajustes, e.g. "⌃⌥N".
        let display: String
    }

    /// ⌃⌥N: new note, ready to type.
    static let newNote = Shortcut(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey), display: "⌃⌥N")
    /// ⌃⌥B: show or hide (minimize) Bilhetes.
    static let toggleGroup = Shortcut(keyCode: UInt32(kVK_ANSI_B), modifiers: UInt32(controlKey | optionKey), display: "⌃⌥B")

    private static let signature: OSType = 0x424C_4854 // "BLHT"
    private static var actions: [UInt32: () -> Void] = [:]
    private static var references: [EventHotKeyRef] = []
    private static var handler: EventHandlerRef?

    /// Registers the shortcuts (again), replacing any registered before.
    static func register(_ shortcuts: [(Shortcut, () -> Void)]) {
        unregisterAll()
        installHandlerIfNeeded()
        for (index, entry) in shortcuts.enumerated() {
            let id = UInt32(index + 1)
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                entry.0.keyCode,
                entry.0.modifiers,
                EventHotKeyID(signature: signature, id: id),
                GetApplicationEventTarget(),
                0,
                &reference
            )
            if status == noErr, let reference {
                references.append(reference)
                actions[id] = entry.1
            } else {
                Log.app.error("Global shortcut \(entry.0.display, privacy: .public) unavailable (\(status))")
            }
        }
    }

    static func unregisterAll() {
        for reference in references {
            UnregisterEventHotKey(reference)
        }
        references.removeAll()
        actions.removeAll()
    }

    fileprivate static func fire(_ id: UInt32) {
        actions[id]?()
    }

    private static func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &spec, nil, &handler)
    }
}

/// Carbon calls this on the main thread for every registered shortcut that is pressed.
nonisolated private func hotKeyHandler(_ next: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }
    let id = hotKeyID.id
    MainActor.assumeIsolated {
        GlobalHotKeys.fire(id)
    }
    return noErr
}
