import CoreGraphics
import Foundation
import Observation

/// Screen corner where the bubbles line up (the open cards go beside them, toward the middle).
nonisolated enum BubbleCorner: String, CaseIterable, Identifiable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    var id: String { rawValue }

    var isTop: Bool { self == .topLeft || self == .topRight }
    var isLeft: Bool { self == .topLeft || self == .bottomLeft }

    var title: String {
        switch self {
        case .topLeft: "Superior Esquerdo"
        case .topRight: "Superior Direito"
        case .bottomLeft: "Inferior Esquerdo"
        case .bottomRight: "Inferior Direito"
        }
    }
}

/// How each note shows in the column: a round bubble with its initial, or a mini card
/// with its title and a summary line.
nonisolated enum BubbleStyle: String, CaseIterable, Identifiable, Sendable {
    case bubbles, miniCards

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bubbles: "Bolinhas"
        case .miniCards: "Mini cards"
        }
    }
}

nonisolated enum BubbleSize: String, CaseIterable, Identifiable, Sendable {
    case small, medium, large

    var id: String { rawValue }

    var diameter: CGFloat {
        switch self {
        case .small: 44
        case .medium: 52
        case .large: 60
        }
    }

    /// Width of a mini card at this size (decision of 08/12/2026: back to wide rows, after
    /// trying squares, so the title and the start of the text are readable).
    var miniCardWidth: CGFloat {
        switch self {
        case .small: 164
        case .medium: 186
        case .large: 208
        }
    }

    /// Height of a mini card: about 4.5 times narrower than wide (two compact lines), the
    /// proportion the user picked from a screenshot.
    var miniCardHeight: CGFloat {
        (miniCardWidth / 4.5).rounded()
    }

    var title: String {
        switch self {
        case .small: "Pequeno"
        case .medium: "Médio"
        case .large: "Grande"
        }
    }
}

/// Where the bubbles go and how big they are. Kept per Mac (not synced): each Mac has its
/// own screens. The group sits in `corner` of the main screen, unless it was dragged
/// somewhere else (`anchor`); then `corner` only says which way it grows.
@Observable
final class BubbleSettings {
    static let cornerKey = "bubbleCorner"
    static let sizeKey = "bubbleSize"
    static let styleKey = "bubbleStyle"
    static let anchorXKey = "bubbleAnchorX"
    static let anchorYKey = "bubbleAnchorY"
    static let keepOnTopKey = "keepOnTop"
    static let minimizedKey = "groupMinimized"
    static let globalShortcutsKey = "globalShortcuts"
    static let checkForUpdatesKey = "checkForUpdates"
    static let visibleGroupKey = "visibleGroup"
    static let localGroupsKey = "localGroups"

    @ObservationIgnored private let defaults: UserDefaults
    /// Called after any change (set by `NoteWindowManager` to move the bubbles).
    @ObservationIgnored var onChange: () -> Void = {}

    /// Picking a corner (also the one already set) puts a dragged group back in that corner.
    var corner: BubbleCorner {
        didSet {
            guard !isMoving, corner != oldValue || anchor != nil else { return }
            defaults.set(corner.rawValue, forKey: Self.cornerKey)
            setAnchor(nil)
            onChange()
        }
    }

    /// Every card and bubble above other apps' windows, on every Space (the whole app, not
    /// one note).
    var keepOnTop: Bool {
        didSet {
            guard keepOnTop != oldValue else { return }
            defaults.set(keepOnTop, forKey: Self.keepOnTopKey)
            if keepOnTop {
                isAutoRetracted = false // Pinned: always open.
            }
            onChange()
        }
    }

    /// Bubbles or mini cards (per Mac).
    var style: BubbleStyle {
        didSet {
            guard style != oldValue else { return }
            defaults.set(style.rawValue, forKey: Self.styleKey)
            onChange()
        }
    }

    /// Width of one slot of the column (a bubble or a mini card).
    var slotWidth: CGFloat {
        style == .miniCards ? size.miniCardWidth : size.diameter
    }

    /// Gap between slots of the column: mini cards sit closer together (decision of 08/12/2026).
    var slotSpacing: CGFloat {
        style == .miniCards ? 5 : ScreenPlacement.bubbleSpacing
    }

    /// Height of one slot of the column.
    var slotHeight: CGFloat {
        style == .miniCards ? size.miniCardHeight : size.diameter
    }

    /// ⌃⌥N and ⌃⌥B work from any app (see `GlobalHotKeys`). On unless turned off.
    var globalShortcuts: Bool {
        didSet {
            guard globalShortcuts != oldValue else { return }
            defaults.set(globalShortcuts, forKey: Self.globalShortcutsKey)
            onChange()
        }
    }

    /// Look for a new version on GitHub at most once a day (see `UpdateChecker`). On unless
    /// turned off; "Procurar Atualizações…" works either way.
    var checkForUpdates: Bool {
        didSet { defaults.set(checkForUpdates, forKey: Self.checkForUpdatesKey) }
    }

    /// The notes group shown on this Mac; `nil` shows every note (the default).
    var visibleGroup: String? {
        didSet {
            guard !NoteGroups.same(visibleGroup, oldValue) else { return }
            if let visibleGroup {
                defaults.set(visibleGroup, forKey: Self.visibleGroupKey)
            } else {
                defaults.removeObject(forKey: Self.visibleGroupKey)
            }
            onChange()
        }
    }

    /// Groups created on this Mac that may have no note yet (the rest come from the notes).
    var localGroups: [String] {
        didSet {
            guard localGroups != oldValue else { return }
            defaults.set(localGroups, forKey: Self.localGroupsKey)
        }
    }

    /// The whole group is shrunk into one bubble.
    var isMinimized: Bool {
        didSet {
            guard isMinimized != oldValue else { return }
            defaults.set(isMinimized, forKey: Self.minimizedKey)
            onChange()
        }
    }

    /// The group folded into its bubble by itself because the pointer left it (pin off, see
    /// `AutoRetractPolicy`). Not saved: the app always starts open.
    var isAutoRetracted = false {
        didSet {
            guard isAutoRetracted != oldValue else { return }
            onChange()
        }
    }

    /// Only the single bubble is on screen: minimized by hand or folded by itself.
    var showsSingleBubble: Bool {
        isMinimized || isAutoRetracted
    }

    /// Brings the whole group back, however it was folded.
    func showGroup() {
        isAutoRetracted = false
        isMinimized = false
    }

    /// Outer corner of the first bubble, in screen coordinates, after the group was dragged;
    /// `nil` while it sits in `corner` of the main screen.
    private(set) var anchor: CGPoint?
    @ObservationIgnored private var isMoving = false

    /// The group was dropped: it stays at `anchor` and grows as for `corner`.
    func move(to anchor: CGPoint, growingAs corner: BubbleCorner) {
        isMoving = true
        self.corner = corner
        isMoving = false
        defaults.set(corner.rawValue, forKey: Self.cornerKey)
        setAnchor(anchor)
        onChange()
    }

    private func setAnchor(_ point: CGPoint?) {
        anchor = point
        if let point {
            defaults.set(Double(point.x), forKey: Self.anchorXKey)
            defaults.set(Double(point.y), forKey: Self.anchorYKey)
        } else {
            defaults.removeObject(forKey: Self.anchorXKey)
            defaults.removeObject(forKey: Self.anchorYKey)
        }
    }

    var size: BubbleSize {
        didSet {
            guard size != oldValue else { return }
            defaults.set(size.rawValue, forKey: Self.sizeKey)
            onChange()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        corner = defaults.string(forKey: Self.cornerKey).flatMap(BubbleCorner.init(rawValue:)) ?? .topLeft
        size = defaults.string(forKey: Self.sizeKey).flatMap(BubbleSize.init(rawValue:)) ?? .medium
        style = defaults.string(forKey: Self.styleKey).flatMap(BubbleStyle.init(rawValue:)) ?? .bubbles
        keepOnTop = defaults.bool(forKey: Self.keepOnTopKey)
        isMinimized = defaults.bool(forKey: Self.minimizedKey)
        globalShortcuts = defaults.object(forKey: Self.globalShortcutsKey) as? Bool ?? true
        checkForUpdates = defaults.object(forKey: Self.checkForUpdatesKey) as? Bool ?? true
        visibleGroup = defaults.string(forKey: Self.visibleGroupKey).flatMap(NoteGroups.cleaned)
        localGroups = NoteGroups.sorted(defaults.stringArray(forKey: Self.localGroupsKey) ?? [])
        if defaults.object(forKey: Self.anchorXKey) != nil, defaults.object(forKey: Self.anchorYKey) != nil {
            anchor = CGPoint(x: defaults.double(forKey: Self.anchorXKey), y: defaults.double(forKey: Self.anchorYKey))
        }
    }
}
