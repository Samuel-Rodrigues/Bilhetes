import AppKit
import SwiftUI

/// The Trash window: deleted notes stay here until deleted permanently by hand.
final class TrashWindowController: NSWindowController, NSWindowDelegate {
    private unowned let manager: NoteWindowManager

    init(manager: NoteWindowManager) {
        self.manager = manager
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 680, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: true
        )
        window.title = "Lixeira"
        window.minSize = NSSize(width: 520, height: 320)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)

        window.delegate = self
        let view = TrashView(
            store: manager.store,
            restore: { [weak self] in self?.manager.restore($0) },
            deleteForever: { [weak self] in self?.confirmDeleteForever($0) },
            emptyTrash: { [weak self] in self?.confirmEmptyTrash() }
        )
        let hostingView = NSHostingView(rootView: view)
        hostingView.sizingOptions = []
        window.contentView = hostingView
        window.center()
        window.setFrameAutosaveName("Lixeira")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func confirmDeleteForever(_ note: NoteModel) {
        confirm(
            message: "Apagar “\(note.title)” permanentemente?",
            button: "Apagar"
        ) { [weak self] in
            self?.manager.deletePermanently(note)
        }
    }

    private func confirmEmptyTrash() {
        let count = manager.store.trash.count
        guard count > 0 else { return }
        confirm(
            message: count == 1
                ? "Apagar permanentemente a nota da Lixeira?"
                : "Apagar permanentemente as \(count) notas da Lixeira?",
            button: "Esvaziar Lixeira"
        ) { [weak self] in
            self?.manager.emptyTrash()
        }
    }

    private func confirm(message: String, button: String, action: @escaping () -> Void) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = "Esta ação não pode ser desfeita."
        let destructive = alert.addButton(withTitle: button)
        destructive.hasDestructiveAction = true
        alert.addButton(withTitle: "Cancelar")
        alert.beginSheetModal(for: window) { response in
            if response == .alertFirstButtonReturn {
                action()
            }
        }
    }
}
