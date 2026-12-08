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

    var title: String {
        switch self {
        case .small: "Pequeno"
        case .medium: "Médio"
        case .large: "Grande"
        }
    }
}

/// Where the bubbles go and how big they are. Kept per Mac (not synced): each Mac has its
/// own screens.
@Observable
final class BubbleSettings {
    static let cornerKey = "bubbleCorner"
    static let sizeKey = "bubbleSize"

    @ObservationIgnored private let defaults: UserDefaults
    /// Called after any change (set by `NoteWindowManager` to move the bubbles).
    @ObservationIgnored var onChange: () -> Void = {}

    var corner: BubbleCorner {
        didSet {
            guard corner != oldValue else { return }
            defaults.set(corner.rawValue, forKey: Self.cornerKey)
            onChange()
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
    }
}
