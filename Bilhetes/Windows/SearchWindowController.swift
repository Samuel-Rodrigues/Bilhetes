import AppKit
import SwiftUI

/// The search panel (⌘F, or the magnifying glass on the group bar): a borderless glass
/// panel near the top of the main screen, like Spotlight. It closes when a note is opened,
/// with Esc, or when you click elsewhere.
final class SearchWindowController: NSWindowController, NSWindowDelegate {
    private let store: NoteStore
    private let openNote: (UUID) -> Void

    init(store: NoteStore, openNote: @escaping (UUID) -> Void) {
        self.store = store
        self.openNote = openNote
        let panel = SearchPanel(
            contentRect: CGRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: panel)
        panel.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        guard let window else { return }
        // A fresh view each time: empty field, first note selected.
        let view = SearchView(
            store: store,
            open: { [weak self] id in
                self?.hide()
                self?.openNote(id)
            },
            close: { [weak self] in self?.hide() }
        )
        let hostingView = NSHostingView(rootView: view)
        hostingView.sizingOptions = []
        window.contentView = hostingView
        let screen = Screens.primary
        window.setFrame(CGRect(
            x: (screen.midX - 300).rounded(),
            y: (screen.maxY - screen.height * 0.22 - 400).rounded(),
            width: 600,
            height: 400
        ), display: true)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func hide() {
        window?.orderOut(nil)
    }

    /// Clicking another Bilhetes window closes the search (another app: `hidesOnDeactivate`).
    /// It waits a moment: while the app is still activating, focus can bounce.
    func windowDidResignKey(_ notification: Notification) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, let window, window.isVisible, !window.isKeyWindow,
                  NSApp.isActive, let key = NSApp.keyWindow, key !== window else { return }
            hide()
        }
    }
}

/// Borderless, but it must take typing.
private final class SearchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
