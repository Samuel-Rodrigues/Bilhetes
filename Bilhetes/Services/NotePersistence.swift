import Foundation
import os

/// Reads and writes `notes.json`.
///
/// Every save first copies the current file to `notes.json.bak`, then writes atomically.
/// A file that cannot be read is moved aside (never overwritten) and the backup is used.
nonisolated struct NotePersistence: Sendable {
    let directory: URL

    var fileURL: URL { directory.appendingPathComponent("notes.json") }
    var backupURL: URL { directory.appendingPathComponent("notes.json.bak") }

    static func standard() -> NotePersistence {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return NotePersistence(directory: base.appendingPathComponent("Bilhetes", isDirectory: true))
    }

    func load() -> [NoteRecord] {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: fileURL.path) {
            do {
                return try decode(at: fileURL)
            } catch {
                Log.store.error("Cannot read notes.json: \(error.localizedDescription, privacy: .public)")
                moveAside(fileURL)
            }
        }
        if fileManager.fileExists(atPath: backupURL.path) {
            do {
                let notes = try decode(at: backupURL)
                Log.store.notice("Recovered \(notes.count) note(s) from the backup")
                return notes
            } catch {
                Log.store.error("Cannot read the backup: \(error.localizedDescription, privacy: .public)")
            }
        }
        return []
    }

    func save(_ notes: [NoteRecord]) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(NotesFile(notes: notes))
        if fileManager.fileExists(atPath: fileURL.path) {
            try? fileManager.removeItem(at: backupURL)
            try? fileManager.copyItem(at: fileURL, to: backupURL)
        }
        try data.write(to: fileURL, options: .atomic)
    }

    private func decode(at url: URL) throws -> [NoteRecord] {
        let data = try Data(contentsOf: url)
        return try Self.decoder.decode(NotesFile.self, from: data).notes
    }

    /// Keeps an unreadable file for manual recovery instead of overwriting it on the next save.
    private func moveAside(_ url: URL) {
        let stamp = Int(Date().timeIntervalSince1970)
        let target = directory.appendingPathComponent("notes-unreadable-\(stamp).json")
        do {
            try FileManager.default.moveItem(at: url, to: target)
            Log.store.notice("Moved the unreadable file to \(target.lastPathComponent, privacy: .public)")
        } catch {
            Log.store.error("Cannot move the unreadable file: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
