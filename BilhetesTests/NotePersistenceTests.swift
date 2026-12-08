import Foundation
import Testing
@testable import Bilhetes

@Suite struct NotePersistenceTests {
    @Test func missingFileLoadsNoNotes() throws {
        let folder = try TemporaryDirectory()
        #expect(folder.persistence.load().isEmpty)
    }

    @Test func saveThenLoadRoundTrips() throws {
        let folder = try TemporaryDirectory()
        let notes = [sampleRecord(), sampleRecord(text: "Linha 1\nLinha 2 com acentuação ✓", seconds: 10)]
        try folder.persistence.save(notes)
        #expect(folder.persistence.load() == notes)
    }

    @Test func collapsedNoteRoundTrips() throws {
        let folder = try TemporaryDirectory()
        var note = sampleRecord()
        note.isCollapsed = true
        note.collapsedAt = Date(timeIntervalSinceReferenceDate: 812_000_000)
        try folder.persistence.save([note])
        #expect(folder.persistence.load() == [note])
    }

    @Test func saveCreatesTheFolder() throws {
        let folder = try TemporaryDirectory()
        let nested = NotePersistence(directory: folder.url.appendingPathComponent("a/b", isDirectory: true))
        try nested.save([sampleRecord()])
        #expect(nested.load().count == 1)
    }

    @Test func fileHasVersionAndReadableFrame() throws {
        let folder = try TemporaryDirectory()
        try folder.persistence.save([sampleRecord()])
        let json = try String(contentsOf: folder.persistence.fileURL, encoding: .utf8)
        #expect(json.contains("\"version\" : 1"))
        #expect(json.contains("\"width\" : 240"))
        #expect(json.contains("\"color\" : \"blue\""))
    }

    @Test func secondSaveKeepsThePreviousVersionAsBackup() throws {
        let folder = try TemporaryDirectory()
        let first = [sampleRecord(text: "primeira")]
        try folder.persistence.save(first)
        #expect(!FileManager.default.fileExists(atPath: folder.persistence.backupURL.path))

        try folder.persistence.save([sampleRecord(text: "segunda")])
        let backup = NotePersistence(directory: folder.url)
        try FileManager.default.removeItem(at: backup.fileURL)
        #expect(backup.load() == first)
    }

    @Test func unreadableFileFallsBackToBackupAndIsKept() throws {
        let folder = try TemporaryDirectory()
        let good = [sampleRecord(text: "boa")]
        try folder.persistence.save(good)
        try folder.persistence.save([sampleRecord(text: "mais nova")])
        try Data("{ não é json".utf8).write(to: folder.persistence.fileURL)

        #expect(folder.persistence.load() == good)

        let files = try FileManager.default.contentsOfDirectory(atPath: folder.url.path)
        #expect(!files.contains("notes.json"))
        #expect(files.contains { $0.hasPrefix("notes-unreadable-") })
    }

    @Test func unreadableFileWithoutBackupLoadsNothing() throws {
        let folder = try TemporaryDirectory()
        try Data("lixo".utf8).write(to: folder.persistence.fileURL)
        #expect(folder.persistence.load().isEmpty)
    }

    @Test func olderFilesWithoutNewerFieldsStillLoad() throws {
        let folder = try TemporaryDirectory()
        let json = """
        {"version": 1, "notes": [{
          "id": "6F1C2A4E-6D0B-4B8C-9C55-1E5E2B1A0001",
          "createdAt": "2026-12-05T10:00:00Z",
          "frame": {"x": 1, "y": 2, "width": 3, "height": 4}
        }]}
        """
        try Data(json.utf8).write(to: folder.persistence.fileURL)

        let notes = folder.persistence.load()
        #expect(notes.count == 1)
        #expect(notes.first?.text == "")
        #expect(notes.first?.color == .yellow)
        #expect(notes.first?.isPinned == false)
        #expect(notes.first?.updatedAt == notes.first?.createdAt)
        #expect(notes.first?.isCollapsed == false)
        #expect(notes.first?.collapsedAt == nil)
        #expect(notes.first?.deletedAt == nil)
    }

    @Test func unknownColorFallsBackToYellow() throws {
        let folder = try TemporaryDirectory()
        let json = """
        {"version": 1, "notes": [{
          "id": "6F1C2A4E-6D0B-4B8C-9C55-1E5E2B1A0002",
          "createdAt": "2026-12-05T10:00:00Z",
          "color": "turquesa",
          "frame": {"x": 1, "y": 2, "width": 3, "height": 4}
        }]}
        """
        try Data(json.utf8).write(to: folder.persistence.fileURL)
        #expect(folder.persistence.load().first?.color == .yellow)
    }
}
