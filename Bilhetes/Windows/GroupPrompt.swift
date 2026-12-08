import AppKit

/// Asks for a group name (new group, rename). `nil` when cancelled or left blank.
enum GroupPrompt {
    static func askName(title: String, message: String, button: String, initial: String = "") -> String? {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancelar")
        let field = NSTextField(string: initial)
        field.placeholderString = "Nome do grupo"
        field.frame = CGRect(x: 0, y: 0, width: 240, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return NoteGroups.cleaned(field.stringValue)
    }
}
