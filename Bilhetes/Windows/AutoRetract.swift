import AppKit

/// Folds the group into its single bubble a moment after the pointer leaves the app, and
/// opens it again when the pointer rests on the bubble (`AutoRetractPolicy`; only with the
/// pin off). The pointer is watched with event monitors (no timers, no privacy permission):
/// only while the group is open and unpinned, and each move costs one check at most, since a
/// pending fold is checked again when it is due. "Inside" means anywhere in the rectangle
/// around the whole group (bar, bubbles, open cards, "+"), gaps between them included, or
/// over any other window of the app (Ajustes, Busca, Lixeira).
final class AutoRetract {
    private let settings: BubbleSettings
    /// A drag or a reorder of the dock is under way (set by `NoteWindowManager`).
    var isInteracting: () -> Bool = { false }
    /// The rectangle around everything of the group on screen (set by `NoteWindowManager`).
    var groupArea: () -> CGRect = { .null }
    /// Where the single bubble goes (set by `NoteWindowManager`).
    var singleBubbleFrame: () -> CGRect = { .zero }
    /// The group just folded by itself (set by `NoteWindowManager`, for the first-time hint).
    var didRetract: () -> Void = {}

    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private var retractTask: Task<Void, Never>?
    private var expandTask: Task<Void, Never>?
    /// See `AutoRetractPolicy.Situation.isArmed`.
    private var isArmed = false
    private var openMenus = 0
    /// The bubble appeared under a still pointer: it opens only after the pointer leaves it
    /// and comes back (otherwise it could open and fold over and over).
    private var ignoresHoverUntilExit = false

    init(settings: BubbleSettings) {
        self.settings = settings
    }

    /// Starts watching (after the notes are on screen). The group stays open until the
    /// pointer has been over it or the user went to another app.
    func start() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.appWasLeft() }
            },
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.openMenus += 1 }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuClosed() }
            },
        ]
        if !NSApp.isActive {
            isArmed = true
        }
        update()
        pointerMoved()
    }

    /// Follows the settings (pin, minimized, folded): watches the pointer only while needed.
    func update() {
        let situation = situation(pointerInside: false)
        let watching = AutoRetractPolicy.watchesPointer(situation) && !observers.isEmpty
        if watching, monitors.isEmpty {
            let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseUp, .rightMouseUp, .leftMouseDragged]
            if let global = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.pointerMoved() }
            }) {
                monitors.append(global)
            }
            if let local = NSEvent.addLocalMonitorForEvents(matching: kinds, handler: { [weak self] event in
                MainActor.assumeIsolated { self?.pointerMoved() }
                return event
            }) {
                monitors.append(local)
            }
        } else if !watching, !monitors.isEmpty {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
            cancelRetract()
        }
        if !AutoRetractPolicy.shouldExpandOnHover(situation) {
            cancelExpand()
        }
    }

    /// The group was opened by a click, a menu or a shortcut: it stays open until the
    /// pointer comes over it (or the user goes to another app).
    func openedByHand() {
        isArmed = false
        cancelRetract()
    }

    /// The pointer came onto (`true`) or left (`false`) the single bubble.
    func singleBubbleHover(_ inside: Bool) {
        guard inside else {
            ignoresHoverUntilExit = false
            cancelExpand()
            return
        }
        guard !ignoresHoverUntilExit, AutoRetractPolicy.shouldExpandOnHover(situation(pointerInside: true)) else { return }
        cancelExpand()
        guard AutoRetractPolicy.expandDelay > 0 else {
            expand()
            return
        }
        expandTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(AutoRetractPolicy.expandDelay))
            guard !Task.isCancelled, let self else { return }
            expandTask = nil
            guard AutoRetractPolicy.shouldExpandOnHover(situation(pointerInside: true)) else { return }
            expand()
        }
    }

    private func expand() {
        isArmed = true // The pointer is over the group.
        settings.isAutoRetracted = false
    }

    // MARK: Private

    private func menuClosed() {
        openMenus = max(openMenus - 1, 0)
        pointerMoved()
    }

    private func appWasLeft() {
        isArmed = true
        pointerMoved()
    }

    /// Any pointer move (here or in another app): schedules a fold when the pointer is out.
    private func pointerMoved() {
        guard !monitors.isEmpty, retractTask == nil else { return }
        if pointerIsInside {
            isArmed = true
            return
        }
        guard isArmed else { return }
        retractTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(AutoRetractPolicy.retractDelay))
            guard !Task.isCancelled, let self else { return }
            retractTask = nil
            retractIfNeeded()
        }
    }

    private func retractIfNeeded() {
        let inside = pointerIsInside
        if inside {
            isArmed = true
        }
        guard AutoRetractPolicy.shouldRetract(situation(pointerInside: inside)) else { return }
        ignoresHoverUntilExit = singleBubbleFrame().contains(NSEvent.mouseLocation)
        settings.isAutoRetracted = true
        didRetract()
    }

    private func situation(pointerInside: Bool) -> AutoRetractPolicy.Situation {
        AutoRetractPolicy.Situation(
            keepOnTop: settings.keepOnTop,
            isMinimized: settings.isMinimized,
            isRetracted: settings.isAutoRetracted,
            isArmed: isArmed,
            pointerInside: pointerInside,
            isBusy: isBusy
        )
    }

    /// Writing in a note (or Ajustes, Busca, Lixeira in front), a menu open, a mouse button
    /// down, a drag of the dock, an alert.
    private var isBusy: Bool {
        NSEvent.pressedMouseButtons != 0
            || openMenus > 0
            || NSApp.modalWindow != nil
            || (NSApp.isActive && NSApp.keyWindow?.isVisible == true)
            || isInteracting()
    }

    /// The pointer is in the group's rectangle, or over another window of the app.
    private var pointerIsInside: Bool {
        let point = NSEvent.mouseLocation
        if groupArea().contains(point) {
            return true
        }
        let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
        guard let window = NSApp.window(withWindowNumber: number) else { return false }
        return window.isVisible
    }

    private func cancelRetract() {
        retractTask?.cancel()
        retractTask = nil
    }

    private func cancelExpand() {
        expandTask?.cancel()
        expandTask = nil
    }
}
