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

    @Test func closingAndOpeningAreSavedButAreNotEdits() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: .zero, now: date(0))
        store.saveNow()

        store.setCollapsed(true, of: note, now: date(5))
        #expect(note.updatedAt == date(0))
        store.saveNow()
        #expect(try #require(folder.persistence.load().first).isCollapsed)

        store.setCollapsed(true, of: note, now: date(9))
        #expect(!store.hasUnsavedChanges)
    }

    @Test func cardSizeSurvivesClosingOpeningAndReloading() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let note = store.createNote(frame: CGRect(x: 0, y: 0, width: 240, height: 220), now: date(0))
        store.setFrame(CGRect(x: 0, y: 0, width: 410, height: 330), of: note)
        store.setCollapsed(true, of: note, now: date(1))
        store.setCollapsed(false, of: note, now: date(2))
        #expect(note.frame.size == CGSize(width: 410, height: 330))
        store.saveNow()
        #expect(folder.makeStore().notes.first?.frame.size == CGSize(width: 410, height: 330))
    }

    @Test func newNotesGoFirstAndCardsFollowTheirBubbles() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        let b = store.createNote(frame: .zero, now: date(1))
        let c = store.createNote(frame: .zero, now: date(2))
        #expect(store.bubbleOrder.map(\.id) == [c.id, b.id, a.id])

        // Opening cards in any order: they still line up like their bubbles.
        for note in [a, b, c] {
            store.setCollapsed(true, of: note)
        }
        store.setCollapsed(false, of: c)
        store.setCollapsed(false, of: a)
        #expect(store.openOrder.map(\.id) == [c.id, a.id])
    }

    @Test func reorderingMovesBubblesAndCardsAndIsSaved() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        let b = store.createNote(frame: .zero, now: date(1))
        let c = store.createNote(frame: .zero, now: date(2))
        store.saveNow()

        store.move(a, to: 0) // was c, b, a
        #expect(store.bubbleOrder.map(\.id) == [a.id, c.id, b.id])
        #expect(store.openOrder.map(\.id) == [a.id, c.id, b.id])
        #expect(a.updatedAt == date(0) && c.updatedAt == date(2)) // not an edit
        store.move(c, to: 2)
        #expect(store.bubbleOrder.map(\.id) == [a.id, b.id, c.id])

        store.saveNow()
        #expect(folder.makeStore().bubbleOrder.map(\.id) == [a.id, b.id, c.id])
    }

    @Test func reorderingToTheSamePlaceChangesNothing() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        store.createNote(frame: .zero, now: date(1))
        store.move(a, to: 0)
        store.saveNow()
        store.move(a, to: 0)
        #expect(!store.hasUnsavedChanges)
    }

    @Test func reorderingInsideAGroupKeepsTheOtherGroupsInPlace() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a1 = store.createNote(frame: .zero, group: "A", now: date(0))
        let b1 = store.createNote(frame: .zero, group: "B", now: date(1))
        let a2 = store.createNote(frame: .zero, group: "A", now: date(2))
        let b2 = store.createNote(frame: .zero, group: "B", now: date(3))
        let a3 = store.createNote(frame: .zero, group: "A", now: date(4))
        let groupA = { store.bubbleOrder.filter { $0.group == "A" } }

        // Newest first: a3, b2, a2, b1, a1.
        store.move(a1, to: 0, among: groupA()) // a1 first among A
        #expect(groupA().map(\.id) == [a1.id, a3.id, a2.id])
        #expect(store.bubbleOrder.filter { $0.group == "B" }.map(\.id) == [b2.id, b1.id])

        store.move(a1, to: 2, among: groupA()) // back to the end of A
        #expect(groupA().map(\.id) == [a3.id, a2.id, a1.id])
    }

    @Test func newNotesGoFirstAfterReordering() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        let b = store.createNote(frame: .zero, now: date(1))
        store.move(a, to: 0) // a, b
        let c = store.createNote(frame: .zero, now: date(2))
        #expect(store.bubbleOrder.map(\.id) == [c.id, a.id, b.id])
    }

    @Test func notesSavedBeforeNewestFirstKeepTheirPlace() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        let b = store.createNote(frame: .zero, now: date(1))
        store.saveNow()
        // Older files have no place for notes never reordered: creation order, oldest first.
        let file = folder.url.appendingPathComponent("notes.json")
        let text = try String(contentsOf: file, encoding: .utf8)
            .replacingOccurrences(of: #""sortIndex" : -?[0-9.]+,?\s*"#, with: "", options: .regularExpression)
        try text.write(to: file, atomically: true, encoding: .utf8)
        let reopened = folder.makeStore()
        #expect(reopened.bubbleOrder.map(\.id) == [a.id, b.id])
        let c = reopened.createNote(frame: .zero, now: date(2))
        #expect(reopened.bubbleOrder.map(\.id) == [c.id, a.id, b.id])
    }

    @Test func restoredNoteGoesBackToItsPlace() throws {
        let folder = try TemporaryDirectory()
        let store = folder.makeStore()
        let a = store.createNote(frame: .zero, now: date(0))
        let b = store.createNote(frame: .zero, now: date(1))
        let c = store.createNote(frame: .zero, now: date(2))
        store.move(b, to: 0) // b, c, a
        store.setText("algo", of: c, now: date(3))
        store.setCollapsed(true, of: c)
        store.moveToTrash(c, now: date(4))
        #expect(store.bubbleOrder.map(\.id) == [b.id, a.id])
        store.restore(c, now: date(5))
        #expect(!c.isCollapsed)
        #expect(store.bubbleOrder.map(\.id) == [b.id, c.id, a.id])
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

@MainActor
@Suite struct BubbleSettingsTests {
    @Test func defaultsToTheTopLeftCornerAtMediumSize() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        #expect(settings.corner == .topLeft)
        #expect(settings.size == .medium)
    }

    @Test func changesAreKeptAndAnnounced() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.corner = .bottomLeft
        settings.size = .large
        settings.size = .large // same value: no change
        #expect(changes == 2)

        let reloaded = BubbleSettings(defaults: defaults)
        #expect(reloaded.corner == .bottomLeft)
        #expect(reloaded.size == .large)
    }

    @Test func draggedPositionIsKeptUntilACornerIsPicked() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }

        settings.move(to: CGPoint(x: 400, y: 600), growingAs: .bottomRight)
        #expect(changes == 1)
        let reloaded = BubbleSettings(defaults: defaults)
        #expect(reloaded.anchor == CGPoint(x: 400, y: 600))
        #expect(reloaded.corner == .bottomRight)

        // Picking a corner, even the same one, puts the group back in it.
        settings.corner = .bottomRight
        #expect(settings.anchor == nil)
        #expect(changes == 2)
        #expect(BubbleSettings(defaults: defaults).anchor == nil)
    }

    @Test func keepOnTopAndMinimizedAreKeptAndAnnounced() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        #expect(!settings.keepOnTop && !settings.isMinimized)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.keepOnTop = true
        settings.isMinimized = true
        settings.isMinimized = true // same value: no change
        #expect(changes == 2)
        let reloaded = BubbleSettings(defaults: defaults)
        #expect(reloaded.keepOnTop && reloaded.isMinimized)
    }

    @Test func globalShortcutsAreOnUnlessTurnedOff() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        #expect(BubbleSettings(defaults: defaults).globalShortcuts)
        BubbleSettings(defaults: defaults).globalShortcuts = false
        #expect(!BubbleSettings(defaults: defaults).globalShortcuts)
    }

    @Test func visibleGroupIsEverythingUntilOneIsChosen() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        #expect(settings.visibleGroup == nil)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.visibleGroup = "Trabalho"
        settings.visibleGroup = "trabalho" // the same group
        #expect(changes == 1)
        settings.localGroups = ["Casa"]
        let reloaded = BubbleSettings(defaults: defaults)
        #expect(reloaded.visibleGroup == "Trabalho")
        #expect(reloaded.localGroups == ["Casa"])
        settings.visibleGroup = nil
        #expect(BubbleSettings(defaults: defaults).visibleGroup == nil)
    }

    @Test func styleIsBubblesUntilMiniCardsArePicked() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        let settings = BubbleSettings(defaults: defaults)
        #expect(settings.style == .bubbles)
        #expect(settings.slotWidth == settings.size.diameter)
        settings.style = .miniCards
        #expect(settings.slotWidth == settings.size.miniCardWidth)
        #expect(settings.slotHeight == (settings.size.miniCardWidth / 4.5).rounded())
        #expect(BubbleSettings(defaults: defaults).style == .miniCards)
    }

    @Test func unknownSavedValuesFallBackToTheDefaults() {
        let defaults = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!
        defaults.set("middle", forKey: BubbleSettings.cornerKey)
        defaults.set("huge", forKey: BubbleSettings.sizeKey)
        let settings = BubbleSettings(defaults: defaults)
        #expect(settings.corner == .topLeft)
        #expect(settings.size == .medium)
    }

    @Test func sizesGrowFromSmallToLarge() {
        #expect(BubbleSize.small.diameter < BubbleSize.medium.diameter)
        #expect(BubbleSize.medium.diameter < BubbleSize.large.diameter)
        #expect(BubbleSize.small.diameter > 40) // bigger than the old bubbles
    }
}

@Suite struct EditedLabelTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }

    func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func todayYesterdayAndOlder() {
        let now = at(2026, 12, 8, 15, 0)
        #expect(NoteModel.editedLabel(for: at(2026, 12, 8, 10, 24), now: now, calendar: calendar) == "Hoje, 10:24")
        #expect(NoteModel.editedLabel(for: at(2026, 12, 7, 18, 2), now: now, calendar: calendar) == "Ontem, 18:02")
        let older = NoteModel.editedLabel(for: at(2026, 11, 3, 9, 5), now: now, calendar: calendar)
        #expect(older.hasPrefix("3 de nov"))
        #expect(older.hasSuffix(", 09:05"))
        #expect(NoteModel.editedLabel(for: at(2025, 11, 3, 9, 5), now: now, calendar: calendar).contains("2025"))
    }
}
