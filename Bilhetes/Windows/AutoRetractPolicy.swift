import Foundation

/// When the group folds itself into its single bubble (decision of 09/12/2026): with "Manter
/// por cima" (the pin) off, the whole group shrinks into the bubble a moment after the pointer
/// leaves its rectangle (gaps between its pieces count as inside), and comes back as soon as
/// the pointer is on the bubble. With the pin on, the group
/// always stays open. Pure rules, tested; `AutoRetract` applies them.
nonisolated enum AutoRetractPolicy {
    /// Pointer away this long before the group folds (so passing by does not flicker it).
    static let retractDelay: TimeInterval = 1.0
    /// Pointer on the bubble this long before the group opens again: at once (decision of
    /// 09/12/2026, 0.3 s felt slow).
    static let expandDelay: TimeInterval = 0

    /// What the app is doing right now.
    struct Situation: Equatable {
        /// "Manter por cima" (the pin).
        var keepOnTop = false
        /// Minimized with the yellow button (only a click brings it back).
        var isMinimized = false
        /// Already folded by this rule.
        var isRetracted = false
        /// The pointer has been over the app since it was last opened by hand (or the app
        /// was left for another one): until then, the group stays open.
        var isArmed = true
        /// The pointer is over one of the app's windows.
        var pointerInside = false
        /// The app is in use: writing in a note, a menu open, a drag, a mouse button down,
        /// Ajustes, Busca or Lixeira in front.
        var isBusy = false
    }

    /// Whether the group should fold into its bubble now.
    static func shouldRetract(_ situation: Situation) -> Bool {
        !situation.keepOnTop
            && !situation.isMinimized
            && !situation.isRetracted
            && situation.isArmed
            && !situation.pointerInside
            && !situation.isBusy
    }

    /// Whether the pointer resting on the bubble should open the group again. A group
    /// minimized with the yellow button opens only with a click.
    static func shouldExpandOnHover(_ situation: Situation) -> Bool {
        situation.isRetracted && !situation.isMinimized && !situation.keepOnTop
    }

    /// Whether the pointer needs watching at all (open, not pinned, not minimized).
    static func watchesPointer(_ situation: Situation) -> Bool {
        !situation.keepOnTop && !situation.isMinimized && !situation.isRetracted
    }
}
