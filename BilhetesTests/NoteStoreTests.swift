import CoreGraphics
import Foundation
import Testing
@testable import Bilhetes

@MainActor
@Suite struct NoteStoreTests {
    @Test func loadsWhatIsOnDisk() throws {
        let folder = try TemporaryDirectory()
        try folder.persistence.save([sampleRecord()])
        let store = folder.makeStore()
        #expect(store.notes.map(\.record) == [sampleRecord()].map { record in
            var copy = record
            copy.id = store.notes[0].id
            return copy
        })
    }

    @Test func changesAreSavedOnSaveNow() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: CGRect(x: 10, y: 20, width: 240, height: 220), now: date(0))
        store.setText("Ligar para o dentista", of: note, now: date(30))
        store.setFrame(CGRect(x: 50, y: 60, width: 300, height: 200), of: note)
        #expect(store.hasUnsavedChanges)

        store.saveNow()
        #expect(!store.hasUnsavedChanges)

        let saved = try #require(folder.persistence.load().first)
        #expect(saved.text == "Ligar para o dentista")
        #expect(saved.updatedAt == date(30))
        #expect(saved.frame == StoredRect(x: 50, y: 60, width: 300, height: 200))
    }

    @Test func movingDoesNotChangeTheEditDate() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        store.setFrame(CGRect(x: 1, y: 1, width: 200, height: 200), of: note)
        #expect(note.updatedAt == date(0))
    }

    @Test func sameValueIsNotAChange() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: CGRect(x: 1, y: 1, width: 200, height: 200), now: date(0))
        store.saveNow()

        store.setText("", of: note, now: date(99))
        store.setFrame(CGRect(x: 1, y: 1, width: 200, height: 200), of: note)
        #expect(!store.hasUnsavedChanges)
        #expect(note.updatedAt == date(0))
    }

    @Test func deleteRemovesFromDisk() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let keep = store.createNote(frame: .zero)
        let drop = store.createNote(frame: .zero)
        store.deletePermanently(drop)
        store.saveNow()
        #expect(folder.persistence.load().map(\.id) == [keep.id])
    }

    @Test func debouncedSaveHappensAfterTheDelay() async throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        store.saveDelay = .milliseconds(20)
        store.createNote(frame: .zero)
        #expect(folder.persistence.load().isEmpty)

        for _ in 0..<100 where store.hasUnsavedChanges {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(folder.persistence.load().count == 1)
    }

    @Test func titleIsTheFirstNonEmptyLine() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero)
        #expect(note.title == "Nota vazia")
        #expect(note.isBlank)

        store.setText("\n   \n  Mercado  \nleite", of: note)
        #expect(note.title == "Mercado")
        #expect(!note.isBlank)
    }

    @Test func newNotesUseTheLastChosenColor() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let first = store.createNote(frame: .zero)
        #expect(first.color == .yellow)

        store.setColor(.green, of: first)
        #expect(store.createNote(frame: .zero).color == .green)
        #expect(folder.makeStore().lastColor == .green)
    }

    @Test func colorIsAnEditAndIsSaved() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        store.saveNow()

        store.setColor(.pink, of: note, now: date(10))
        #expect(store.hasUnsavedChanges)
        #expect(note.updatedAt == date(10))
        store.saveNow()
        #expect(folder.persistence.load().first?.color == .pink)
    }

    @Test func pinningIsSavedButIsNotAnEdit() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        store.saveNow()

        store.setPinned(true, of: note)
        #expect(store.hasUnsavedChanges)
        #expect(note.updatedAt == date(0))
        store.saveNow()
        #expect(folder.persistence.load().first?.isPinned == true)

        store.setPinned(true, of: note)
        #expect(!store.hasUnsavedChanges)
    }

    @Test func everyColorHasANameAndSurvivesARoundTrip() throws {
        for color in NoteColor.allCases {
            #expect(!color.displayName.isEmpty)
            #expect(NoteColor(rawValue: color.rawValue) == color)
        }
    }

    @Test func collapsingAndMovingTheBubbleAreSavedButAreNotEdits() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        store.saveNow()

        store.setCollapsed(true, of: note)
        store.setBubbleOrigin(CGPoint(x: 30, y: 40), of: note)
        #expect(note.updatedAt == date(0))
        store.saveNow()

        let saved = try #require(folder.persistence.load().first)
        #expect(saved.isCollapsed)
        #expect(saved.bubbleOrigin == StoredPoint(x: 30, y: 40))

        store.setBubbleOrigin(CGPoint(x: 30, y: 40), of: note)
        #expect(!store.hasUnsavedChanges)
    }

    @Test func initialIsTheFirstLetterOrDigit() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero)
        #expect(note.initial == "")
        store.setText("  — ébano e mais", of: note)
        #expect(note.initial == "É")
        store.setText("\n3 coisas", of: note)
        #expect(note.initial == "3")
    }

    // MARK: Trash

    @Test func deletedNoteGoesToTheTrashAndIsSaved() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero)
        store.setText("Lista do mercado", of: note)

        #expect(store.moveToTrash(note, now: date(100)))
        #expect(store.notes.isEmpty)
        #expect(store.trash.map(\.id) == [note.id])
        #expect(note.deletedAt == date(100))
        store.saveNow()

        let reloaded = folder.makeStore()
        #expect(reloaded.notes.isEmpty)
        #expect(reloaded.trash.first?.text == "Lista do mercado")
        #expect(reloaded.trash.first?.deletedAt == date(100))
    }

    @Test func blankNotesSkipTheTrash() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero)
        store.setText("  \n ", of: note)
        #expect(!store.moveToTrash(note))
        #expect(store.notes.isEmpty)
        #expect(store.trash.isEmpty)
    }

    @Test func trashIsNewestFirstAndKeepsThatOrderAfterReload() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let older = store.createNote(frame: .zero)
        let newer = store.createNote(frame: .zero)
        store.setText("velha", of: older)
        store.setText("nova", of: newer)
        store.moveToTrash(older, now: date(10))
        store.moveToTrash(newer, now: date(20))
        #expect(store.trash.map(\.text) == ["nova", "velha"])
        store.saveNow()
        #expect(folder.makeStore().trash.map(\.text) == ["nova", "velha"])
    }

    @Test func restoreBringsTheNoteBackExpanded() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: CGRect(x: 10, y: 20, width: 240, height: 220), now: date(0))
        store.setText("volta", of: note, now: date(1))
        store.setCollapsed(true, of: note)
        store.moveToTrash(note, now: date(5))

        #expect(store.restore(note))
        #expect(store.trash.isEmpty)
        #expect(store.notes.map(\.id) == [note.id])
        #expect(note.deletedAt == nil)
        #expect(!note.isCollapsed)
        #expect(note.frame == CGRect(x: 10, y: 20, width: 240, height: 220))
        #expect(note.updatedAt == date(1))
        #expect(!store.restore(note))
    }

    @Test func onlyPermanentDeleteAndEmptyTrashRemoveNotesForGood() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let notes = (0..<3).map { index in
            let note = store.createNote(frame: .zero)
            store.setText("nota \(index)", of: note)
            store.moveToTrash(note, now: date(Double(index)))
            return note
        }
        store.deletePermanently(notes[0])
        #expect(store.trash.count == 2)
        store.emptyTrash()
        #expect(store.trash.isEmpty)
        store.saveNow()
        #expect(folder.persistence.load().isEmpty)
    }

    @Test func summaryIsTheLinesAfterTheTitle() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero)
        store.setText("Mercado\n\n leite \npão\ncafé", of: note)
        #expect(note.title == "Mercado")
        #expect(note.summary == "leite · pão · café")
        store.setText("só título", of: note)
        #expect(note.summary.isEmpty)
    }
}
