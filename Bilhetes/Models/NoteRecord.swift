import CoreGraphics
import Foundation

/// A note as stored on disk. Plain value type, independent of the UI.
nonisolated struct NoteRecord: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var text: String
    var color: NoteColor
    var isPinned: Bool
    /// Window frame in global screen coordinates (origin at the bottom-left of the main screen).
    var frame: StoredRect
    /// Shown as a bubble instead of the full note.
    var isCollapsed: Bool
    /// Where the user last dragged the bubble; `nil` puts it at a corner of the note.
    var bubbleOrigin: StoredPoint?

    init(
        id: UUID = UUID(),
        createdAt: Date,
        updatedAt: Date,
        text: String = "",
        color: NoteColor = .yellow,
        isPinned: Bool = false,
        frame: StoredRect,
        isCollapsed: Bool = false,
        bubbleOrigin: StoredPoint? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.text = text
        self.color = color
        self.isPinned = isPinned
        self.frame = frame
        self.isCollapsed = isCollapsed
        self.bubbleOrigin = bubbleOrigin
    }

    // Fields added in later versions must be optional when decoding, so older files still load.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        color = (try? container.decodeIfPresent(NoteColor.self, forKey: .color)) ?? .yellow
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        frame = try container.decode(StoredRect.self, forKey: .frame)
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        bubbleOrigin = try? container.decodeIfPresent(StoredPoint.self, forKey: .bubbleOrigin)
    }
}

/// `CGRect` with readable JSON keys.
nonisolated struct StoredRect: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }

    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// `CGPoint` with readable JSON keys.
nonisolated struct StoredPoint: Codable, Equatable, Sendable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    init(_ point: CGPoint) {
        self.init(x: point.x, y: point.y)
    }

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

/// Root of `notes.json`.
nonisolated struct NotesFile: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var notes: [NoteRecord]

    init(version: Int = NotesFile.currentVersion, notes: [NoteRecord]) {
        self.version = version
        self.notes = notes
    }
}
