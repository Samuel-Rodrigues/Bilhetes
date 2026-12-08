import CloudKit
import Foundation
import os

/// `SyncedNote` ⇄ `CKRecord` of type "Note" (record name = note UUID).
nonisolated enum NoteCloudRecord {
    static let recordType = "Note"

    private enum Field {
        static let createdAt = "createdAt"
        static let updatedAt = "updatedAt"
        static let changedAt = "changedAt"
        static let document = "document"
        static let text = "text"
        static let color = "color"
        static let isPinned = "isPinned"
        static let deletedAt = "deletedAt"
        /// Added 08/12/2026 (production schema: only ever add fields).
        static let group = "group"
    }

    static func recordID(for id: UUID, zoneID: CKRecordZone.ID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    /// Writes the note into `record` (a new record or one rebuilt from saved system fields).
    static func write(_ note: SyncedNote, to record: CKRecord) {
        record[Field.createdAt] = note.createdAt
        record[Field.updatedAt] = note.updatedAt
        record[Field.changedAt] = note.changedAt
        record[Field.document] = (try? JSONEncoder().encode(note.document)).map { String(decoding: $0, as: UTF8.self) }
        record[Field.text] = note.document.plainText
        record[Field.color] = note.color.rawValue
        record[Field.isPinned] = note.isPinned ? 1 : 0
        record[Field.deletedAt] = note.deletedAt
        record[Field.group] = note.group
    }

    /// `nil` when the record is not a readable note.
    static func note(from record: CKRecord) -> SyncedNote? {
        guard record.recordType == recordType,
              let id = UUID(uuidString: record.recordID.recordName),
              let createdAt = record[Field.createdAt] as? Date else { return nil }
        let updatedAt = record[Field.updatedAt] as? Date ?? createdAt
        let document = (record[Field.document] as? String)
            .flatMap { try? JSONDecoder().decode(NoteDocument.self, from: Data($0.utf8)) }
            ?? NoteDocument(plainText: record[Field.text] as? String ?? "")
        return SyncedNote(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            changedAt: record[Field.changedAt] as? Date ?? updatedAt,
            document: document,
            color: (record[Field.color] as? String).flatMap(NoteColor.init(rawValue:)) ?? .yellow,
            isPinned: (record[Field.isPinned] as? Int64 ?? 0) != 0,
            deletedAt: record[Field.deletedAt] as? Date,
            group: (record[Field.group] as? String).flatMap(NoteGroups.cleaned)
        )
    }

    /// Server bookkeeping of a record (change tag etc.), kept so the next save is not a conflict.
    static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}

/// What the sync keeps on disk next to `notes.json`: the engine state and the system
/// fields of each record last seen on the server.
nonisolated struct CloudSyncFile: Codable {
    var zoneName: String
    var engineState: CKSyncEngine.State.Serialization?
    var systemFields: [String: Data]
    /// `CloudSync.fieldsVersion` this Mac has read every note with (`nil`: before groups).
    var fieldsVersion: Int?

    static func load(from url: URL) -> CloudSyncFile? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CloudSyncFile.self, from: data)
    }

    func save(to url: URL) {
        do {
            let data = try JSONEncoder().encode(self)
            try data.write(to: url, options: .atomic)
        } catch {
            Log.sync.error("Cannot save sync state: \(error.localizedDescription, privacy: .public)")
        }
    }
}
