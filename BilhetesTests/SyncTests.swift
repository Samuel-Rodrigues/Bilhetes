import CloudKit
import CoreGraphics
import Foundation
import Testing
@testable import Bilhetes

private func synced(
    id: UUID = UUID(),
    text: String,
    changedAt: Double,
    color: NoteColor = .yellow,
    deletedAt: Double? = nil
) -> SyncedNote {
    SyncedNote(
        id: id,
        createdAt: date(0),
        updatedAt: date(changedAt),
        changedAt: date(changedAt),
        document: NoteDocument(plainText: text),
        color: color,
        isPinned: false,
        deletedAt: deletedAt.map(date)
    )
}

@Suite struct SyncMergeTests {
    let id = UUID()

    @Test func withoutLocalChangesTheRemoteVersionWins() {
        let outcome = SyncMerge.merge(
            local: synced(id: id, text: "local", changedAt: 50),
            remote: synced(id: id, text: "remoto", changedAt: 10),
            localHasPendingChanges: false, copyID: UUID(), now: date(99)
        )
        #expect(!outcome.localWins)
        #expect(outcome.winner.document.plainText == "remoto")
        #expect(outcome.losingCopy == nil)
    }

    @Test func newerLocalChangeWinsAndTheRemoteTextGoesToTheTrash() {
        let copyID = UUID()
        let outcome = SyncMerge.merge(
            local: synced(id: id, text: "local", changedAt: 50),
            remote: synced(id: id, text: "remoto", changedAt: 10, color: .pink),
            localHasPendingChanges: true, copyID: copyID, now: date(99)
        )
        #expect(outcome.localWins)
        #expect(outcome.winner.document.plainText == "local")
        #expect(outcome.losingCopy?.id == copyID)
        #expect(outcome.losingCopy?.document.plainText == "remoto")
        #expect(outcome.losingCopy?.color == .pink)
        #expect(outcome.losingCopy?.deletedAt == date(99))
    }

    @Test func newerRemoteChangeWinsAndTheLocalTextGoesToTheTrash() {
        let outcome = SyncMerge.merge(
            local: synced(id: id, text: "local", changedAt: 10),
            remote: synced(id: id, text: "remoto", changedAt: 50),
            localHasPendingChanges: true, copyID: UUID(), now: date(99)
        )
        #expect(!outcome.localWins)
        #expect(outcome.losingCopy?.document.plainText == "local")
    }

    @Test func sameTextOrBlankLoserMakesNoCopy() {
        let sameText = SyncMerge.merge(
            local: synced(id: id, text: "igual", changedAt: 50, color: .blue),
            remote: synced(id: id, text: "igual", changedAt: 10),
            localHasPendingChanges: true, copyID: UUID(), now: date(99)
        )
        #expect(sameText.localWins)
        #expect(sameText.losingCopy == nil)

        let blank = SyncMerge.merge(
            local: synced(id: id, text: "  ", changedAt: 10),
            remote: synced(id: id, text: "remoto", changedAt: 50),
            localHasPendingChanges: true, copyID: UUID(), now: date(99)
        )
        #expect(blank.losingCopy == nil)
    }

    @Test func tieGoesToTheServerVersion() {
        let outcome = SyncMerge.merge(
            local: synced(id: id, text: "local", changedAt: 10),
            remote: synced(id: id, text: "remoto", changedAt: 10),
            localHasPendingChanges: true, copyID: UUID(), now: date(99)
        )
        #expect(!outcome.localWins)
    }
}

@Suite struct NoteCloudRecordTests {
    let zone = CKRecordZone.ID(zoneName: "Teste", ownerName: CKCurrentUserDefaultName)

    @Test func noteRoundTripsThroughARecord() {
        var note = synced(text: "", changedAt: 30, color: .green, deletedAt: 40)
        note.document = NoteDocument(paragraphs: [
            NoteParagraph(.todo, runs: [TextRun("leite", bold: true)]),
            NoteParagraph(.done, text: "pão"),
        ])
        note.isPinned = true
        let record = CKRecord(recordType: NoteCloudRecord.recordType, recordID: NoteCloudRecord.recordID(for: note.id, zoneID: zone))
        NoteCloudRecord.write(note, to: record)
        #expect(NoteCloudRecord.note(from: record) == note)
        #expect(record["text"] as? String == "leite\npão")
    }

    @Test func recordWithoutDocumentFallsBackToItsText() {
        let id = UUID()
        let record = CKRecord(recordType: NoteCloudRecord.recordType, recordID: NoteCloudRecord.recordID(for: id, zoneID: zone))
        record["createdAt"] = date(0)
        record["text"] = "só texto"
        let note = NoteCloudRecord.note(from: record)
        #expect(note?.id == id)
        #expect(note?.document == NoteDocument(plainText: "só texto"))
        #expect(note?.color == .yellow)
    }

    @Test func otherRecordTypesAreIgnored() {
        let record = CKRecord(recordType: "Outro", recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zone))
        record["createdAt"] = date(0)
        #expect(NoteCloudRecord.note(from: record) == nil)
    }

    @Test func systemFieldsRebuildTheSameRecordID() throws {
        let recordID = NoteCloudRecord.recordID(for: UUID(), zoneID: zone)
        let record = CKRecord(recordType: NoteCloudRecord.recordType, recordID: recordID)
        let rebuilt = try #require(NoteCloudRecord.record(fromSystemFields: NoteCloudRecord.systemFields(of: record)))
        #expect(rebuilt.recordID == recordID)
        #expect(rebuilt.recordType == NoteCloudRecord.recordType)
    }
}

@MainActor
@Suite struct StoreSyncTests {
    private func store(_ folder: TemporaryDirectory) -> (NoteStore, () -> [SyncChange]) {
        let store = folder.makeStore()
        var changes: [SyncChange] = []
        store.onSyncableChange = { changes.append($0) }
        return (store, { defer { changes.removeAll() }; return changes })
    }

    @Test func sharedChangesAreReportedAndWindowChangesAreNot() throws {
        let folder = try TemporaryDirectory()
        let (store, taken) = store(folder)
        let note = store.createNote(frame: .zero, now: date(0))
        #expect(taken() == [.save(note.id)])

        store.setFrame(CGRect(x: 1, y: 1, width: 300, height: 300), of: note)
        store.setCollapsed(true, of: note)
        #expect(taken().isEmpty)

        store.setText("oi", of: note, now: date(1))
        store.setColor(.pink, of: note, now: date(2))
        store.setPinned(true, of: note, now: date(3))
        #expect(taken() == [.save(note.id), .save(note.id), .save(note.id)])
        #expect(note.changedAt == date(3))
        #expect(note.updatedAt == date(2))

        store.moveToTrash(note, now: date(4))
        store.restore(note, now: date(5))
        #expect(taken() == [.save(note.id), .save(note.id)])
        #expect(note.changedAt == date(5))

        store.deletePermanently(note)
        #expect(taken() == [.delete(note.id)])
    }

    @Test func blankNoteMovedToTheTrashIsADeleteAndEmptyTrashDeletesEach() throws {
        let folder = try TemporaryDirectory()
        let (store, taken) = store(folder)
        let blank = store.createNote(frame: .zero)
        _ = taken()
        store.moveToTrash(blank)
        #expect(taken() == [.delete(blank.id)])

        let a = store.createNote(frame: .zero)
        let b = store.createNote(frame: .zero)
        store.setText("a", of: a)
        store.setText("b", of: b)
        store.moveToTrash(a)
        store.moveToTrash(b)
        _ = taken()
        store.emptyTrash()
        #expect(Set(taken().map { "\($0)" }) == Set([SyncChange.delete(a.id), .delete(b.id)].map { "\($0)" }))
    }

    @Test func remoteNoteIsInsertedWithoutAFrameAndIsNotSentBack() throws {
        let folder = try TemporaryDirectory()
        let (store, taken) = store(folder)
        let remote = synced(text: "do outro Mac", changedAt: 10, color: .blue)
        let result = store.applyRemote(remote, localHasPendingChanges: false)
        #expect(result.toSend.isEmpty)
        #expect(taken().isEmpty)
        guard case .inserted(let note) = result.changes.first else {
            Issue.record("expected an insertion")
            return
        }
        #expect(note.frame == .zero)
        #expect(note.text == "do outro Mac")
        #expect(store.notes.map(\.id) == [remote.id])
    }

    @Test func remoteEditUpdatesTheNoteButKeepsItsPlaceOnThisMac() throws {
        let folder = try TemporaryDirectory()
        let (store, _) = store(folder)
        let note = store.createNote(frame: CGRect(x: 10, y: 10, width: 240, height: 220), now: date(0))
        store.setText("antes", of: note, now: date(1))
        store.setCollapsed(true, of: note)
        let before = note.remoteRevision

        var remote = note.synced
        remote.document = NoteDocument(plainText: "depois")
        remote.color = .green
        remote.changedAt = date(20)
        _ = store.applyRemote(remote, localHasPendingChanges: false)

        #expect(note.text == "depois")
        #expect(note.color == .green)
        #expect(note.remoteRevision == before + 1)
        #expect(note.frame == CGRect(x: 10, y: 10, width: 240, height: 220))
        #expect(note.isCollapsed)
    }

    @Test func remoteTrashAndRestoreMoveTheNoteBetweenLists() throws {
        let folder = try TemporaryDirectory()
        let (store, _) = store(folder)
        let note = store.createNote(frame: .zero)
        store.setText("x", of: note)

        var trashed = note.synced
        trashed.deletedAt = date(30)
        trashed.changedAt = date(30)
        _ = store.applyRemote(trashed, localHasPendingChanges: false)
        #expect(store.notes.isEmpty)
        #expect(store.trash.map(\.id) == [note.id])

        var restored = note.synced
        restored.deletedAt = nil
        restored.changedAt = date(40)
        let result = store.applyRemote(restored, localHasPendingChanges: false)
        #expect(store.notes.map(\.id) == [note.id])
        guard case .updated(_, let wasInTrash) = result.changes.first else {
            Issue.record("expected an update")
            return
        }
        #expect(wasInTrash)
    }

    @Test func conflictKeepsTheNewestAndPutsTheOtherInTheTrash() throws {
        let folder = try TemporaryDirectory()
        let (store, _) = store(folder)
        let note = store.createNote(frame: .zero, now: date(0))
        store.setText("editado aqui", of: note, now: date(50))

        var remote = note.synced
        remote.document = NoteDocument(plainText: "editado lá")
        remote.changedAt = date(10)
        let result = store.applyRemote(remote, localHasPendingChanges: true)

        #expect(note.text == "editado aqui")
        #expect(store.trash.map(\.text) == ["editado lá"])
        #expect(result.toSend.count == 2)
        #expect(result.toSend.contains(note.id))
    }

    @Test func remoteDeletionRemovesTheNote() throws {
        let folder = try TemporaryDirectory()
        let (store, _) = store(folder)
        let note = store.createNote(frame: .zero)
        guard case .removed(let removed) = store.applyRemoteDeletion(id: note.id) else {
            Issue.record("expected a removal")
            return
        }
        #expect(removed.id == note.id)
        #expect(store.notes.isEmpty)
        #expect(store.applyRemoteDeletion(id: note.id) == nil)
    }

    @Test func changedAtIsSavedAndOlderFilesUseTheEditDate() throws {
        let folder = try TemporaryDirectory()
        let (store, _) = store(folder)
        let note = store.createNote(frame: .zero, now: date(0))
        store.setPinned(true, of: note, now: date(7))
        store.saveNow()
        #expect(folder.persistence.load().first?.changedAt == date(7))

        let json = """
        {"version": 1, "notes": [{"id": "6F1C2A4E-6D0B-4B8C-9C55-1E5E2B1A0009",
          "createdAt": "2026-12-05T10:00:00Z", "updatedAt": "2026-12-05T11:00:00Z",
          "frame": {"x": 0, "y": 0, "width": 1, "height": 1}}]}
        """
        let other = try TemporaryDirectory()
        try Data(json.utf8).write(to: other.persistence.fileURL)
        let record = try #require(other.persistence.load().first)
        #expect(record.changedAt == record.updatedAt)
    }
}

extension RemoteChange: @retroactive Equatable {
    public static func == (lhs: RemoteChange, rhs: RemoteChange) -> Bool {
        switch (lhs, rhs) {
        case (.inserted(let a), .inserted(let b)), (.removed(let a), .removed(let b)): a === b
        case (.updated(let a, let x), .updated(let b, let y)): a === b && x == y
        default: false
        }
    }
}

@Suite struct GroupSyncTests {
    let zone = CKRecordZone.ID(zoneName: "Teste", ownerName: CKCurrentUserDefaultName)

    @Test func groupRoundTripsThroughARecord() {
        var note = synced(text: "oi", changedAt: 3)
        note.group = "Trabalho"
        let record = CKRecord(recordType: NoteCloudRecord.recordType, recordID: NoteCloudRecord.recordID(for: note.id, zoneID: zone))
        NoteCloudRecord.write(note, to: record)
        #expect(NoteCloudRecord.note(from: record)?.group == "Trabalho")

        note.group = nil
        NoteCloudRecord.write(note, to: record)
        #expect(NoteCloudRecord.note(from: record)?.group == nil)
    }

    @Test func recordFromAnOlderVersionHasNoGroup() {
        let record = CKRecord(recordType: NoteCloudRecord.recordType, recordID: NoteCloudRecord.recordID(for: UUID(), zoneID: zone))
        record["createdAt"] = date(0)
        record["text"] = "oi"
        #expect(NoteCloudRecord.note(from: record)?.group == nil)
    }

    @Test func conflictCopyKeepsTheLosersGroup() {
        let id = UUID()
        var local = synced(id: id, text: "local", changedAt: 5)
        local.group = "A"
        var remote = synced(id: id, text: "remoto", changedAt: 9)
        remote.group = "B"
        let outcome = SyncMerge.merge(local: local, remote: remote, localHasPendingChanges: true, copyID: UUID(), now: date(10))
        #expect(outcome.winner.group == "B")
        #expect(outcome.losingCopy?.group == "A")
    }

    @MainActor
    @Test func movingToAGroupSyncsButIsNotAnEdit() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        var changes: [SyncChange] = []
        store.onSyncableChange = { changes.append($0) }
        let note = store.createNote(frame: .zero, now: date(0))
        changes.removeAll()

        store.setGroup("  Casa  ", of: note, now: date(5))
        #expect(note.group == "Casa")
        #expect(note.changedAt == date(5))
        #expect(note.updatedAt == date(0))
        #expect(changes == [.save(note.id)])

        store.setGroup("Casa", of: note, now: date(6))
        #expect(changes.count == 1) // same group: nothing to send

        store.saveNow()
        #expect(folder.makeStore().notes.first?.group == "Casa")
    }

    @MainActor
    @Test func remoteVersionBringsItsGroup() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        var remote = note.synced
        remote.group = "Trabalho"
        remote.changedAt = date(8)
        _ = store.applyRemote(remote, localHasPendingChanges: false)
        #expect(note.group == "Trabalho")
    }

    @MainActor
    @Test func renamingAndRemovingAGroupTouchEveryNoteInIt() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, group: "trabalho", now: date(0))
        let b = store.createNote(frame: .zero, group: "Trabalho", now: date(1))
        let c = store.createNote(frame: .zero, group: "Casa", now: date(2))
        #expect(store.groups == ["Casa", "trabalho"])

        store.renameGroup("TRABALHO", to: "Escritório")
        #expect(a.group == "Escritório" && b.group == "Escritório")
        #expect(c.group == "Casa")

        store.removeGroup("casa")
        #expect(c.group == nil)
        #expect(store.groups == ["Escritório"])
    }
}

@Suite struct NoteGroupsTests {
    @Test func namesAreTrimmedAndBlankOnesDropped() {
        #expect(NoteGroups.cleaned("  Casa ") == "Casa")
        #expect(NoteGroups.cleaned("   ") == nil)
        #expect(NoteGroups.cleaned(String(repeating: "x", count: 100))?.count == NoteGroups.maxLength)
    }

    @Test func sameIgnoresCaseAndAccents() {
        #expect(NoteGroups.same("Reunião", "reuniao"))
        #expect(!NoteGroups.same("A", nil))
        #expect(NoteGroups.same(nil, nil))
    }

    @Test func sortedIsAlphabeticalWithoutDuplicates() {
        #expect(NoteGroups.sorted(["b", "Ábaco", "B", "c", " "]) == ["Ábaco", "b", "c"])
    }
}
