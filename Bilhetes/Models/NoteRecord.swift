import CoreGraphics
import Foundation

/// A note as stored on disk. Plain value type, independent of the UI.
nonisolated struct NoteRecord: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    var document: NoteDocument
    var color: NoteColor
    var isPinned: Bool
    /// Card size (only the height is used: cards line up beside the bubbles, all the same
    /// width). Older versions also kept the window position here.
    var frame: StoredRect
    /// Card closed: only the bubble shows.
    var isCollapsed: Bool
    /// Place of the note in the order the user arranged on this Mac (bubbles, and the open
    /// cards with them). `nil` until the notes are first reordered: then the note sorts by
    /// creation time, which puts new notes last. Not shared with other Macs.
    var sortIndex: Double?
    /// Group the note belongs to (`nil`: none). Shared with other Macs.
    var group: String?
    /// When the note went to the Trash; `nil` for notes on screen.
    var deletedAt: Date?
    /// Last change shared with other Macs (text, color, pin, Trash). Decides sync conflicts.
    var changedAt: Date

    /// Plain text of the document. Also written to the file, so it stays readable by hand
    /// and loadable by versions without formatting.
    var text: String { document.plainText }

    init(
        id: UUID = UUID(),
        createdAt: Date,
        updatedAt: Date,
        text: String = "",
        document: NoteDocument? = nil,
        color: NoteColor = .yellow,
        isPinned: Bool = false,
        frame: StoredRect,
        isCollapsed: Bool = false,
        sortIndex: Double? = nil,
        deletedAt: Date? = nil,
        changedAt: Date? = nil,
        group: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.document = document ?? NoteDocument(plainText: text)
        self.color = color
        self.isPinned = isPinned
        self.frame = frame
        self.isCollapsed = isCollapsed
        self.sortIndex = sortIndex
        self.deletedAt = deletedAt
        self.changedAt = changedAt ?? updatedAt
        self.group = group
    }

    private enum CodingKeys: String, CodingKey {
        case id, createdAt, updatedAt, text, document, color, isPinned, frame, isCollapsed, sortIndex, deletedAt, changedAt, group
    }

    // Fields added in later versions must be optional when decoding, so older files still load.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        let text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        document = (try? container.decodeIfPresent(NoteDocument.self, forKey: .document)) ?? NoteDocument(plainText: text)
        color = (try? container.decodeIfPresent(NoteColor.self, forKey: .color)) ?? .yellow
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        frame = try container.decode(StoredRect.self, forKey: .frame)
        isCollapsed = try container.decodeIfPresent(Bool.self, forKey: .isCollapsed) ?? false
        sortIndex = try? container.decodeIfPresent(Double.self, forKey: .sortIndex)
        deletedAt = try container.decodeIfPresent(Date.self, forKey: .deletedAt)
        changedAt = try container.decodeIfPresent(Date.self, forKey: .changedAt) ?? max(updatedAt, deletedAt ?? updatedAt)
        group = try? container.decodeIfPresent(String.self, forKey: .group)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(text, forKey: .text)
        try container.encode(document, forKey: .document)
        try container.encode(color, forKey: .color)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encode(frame, forKey: .frame)
        try container.encode(isCollapsed, forKey: .isCollapsed)
        try container.encodeIfPresent(sortIndex, forKey: .sortIndex)
        try container.encodeIfPresent(deletedAt, forKey: .deletedAt)
        try container.encode(changedAt, forKey: .changedAt)
        try container.encodeIfPresent(group, forKey: .group)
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
