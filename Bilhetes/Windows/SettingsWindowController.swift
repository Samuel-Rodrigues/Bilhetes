import AppKit
import SwiftUI

/// The Ajustes window (Bilhetes ▸ Ajustes…, ⌘,). Changes apply right away.
final class SettingsWindowController: NSWindowController {
    init(settings: BubbleSettings, groups: GroupActions) {
        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: true
        )
        window.title = "Ajustes"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        let hostingView = NSHostingView(rootView: SettingsView(settings: settings, groups: groups))
        window.contentView = hostingView
        window.setContentSize(hostingView.fittingSize) // Before centering, or it centers a zero-size window.
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
