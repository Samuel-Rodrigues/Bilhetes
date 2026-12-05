import CoreGraphics
import Foundation
import Observation
import os
import os

/// Live, observable note used by the windows and views. Mutated only through `NoteStore`.
@Observable
final class NoteModel: Identifiable {
    let id: UUID
    let createdAt: Date
    fileprivate(set) var updatedAt: Date
    fileprivate(set) var text: String
    fileprivate(set) var color: NoteColor
    fileprivate(set) var isPinned: Bool
    fileprivate(set) var frame: CGRect

    init(record: NoteRecord) {
        id = record.id
        createdAt = record.createdAt
        updatedAt = record.updatedAt
        text = record.text
        color = record.color
        isPinned = record.isPinned
        frame = record.frame.cgRect
    }

    var record: NoteRecord {
        NoteRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            text: text,
            color: color,
            isPinned: isPinned,
            frame: StoredRect(frame)
        )
    }

    /// First non-empty line, used as the window title and in menus.
    var title: String {
        let line = text.split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        return line.map { String($0.prefix(60)) } ?? "Nota vazia"
    }

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Mutations (only `NoteStore` calls these)

extension NoteModel {
    /// Returns `true` when something changed.
    fileprivate func apply(text newText: String, at date: Date) -> Bool {
        guard newText != text else { return false }
        text = newText
        updatedAt = date
        return true
    }

    fileprivate func apply(frame newFrame: CGRect) -> Bool {
        guard newFrame != frame else { return false }
        frame = newFrame
        return true
    }
}

/// Owns the notes and saves them to disk a short while after each change.
@Observable
final class NoteStore {
    private(set) var notes: [NoteModel]

    @ObservationIgnored private let persistence: NotePersistence
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private(set) var hasUnsavedChanges = false
    @ObservationIgnored var saveDelay: Duration = .milliseconds(500)

    init(persistence: NotePersistence) {
        self.persistence = persistence
        notes = persistence.load().map(NoteModel.init(record:))
        Log.store.info("Loaded \(self.notes.count) note(s)")
    }

    func note(id: UUID) -> NoteModel? {
        notes.first { $0.id == id }
    }

    @discardableResult
    func createNote(frame: CGRect, color: NoteColor = .yellow, now: Date = .now) -> NoteModel {
        let note = NoteModel(record: NoteRecord(createdAt: now, updatedAt: now, color: color, frame: StoredRect(frame)))
        notes.append(note)
        markChanged()
        return note
    }

    func setText(_ text: String, of note: NoteModel, now: Date = .now) {
        if note.apply(text: text, at: now) { markChanged() }
    }

    func setFrame(_ frame: CGRect, of note: NoteModel) {
        if note.apply(frame: frame) { markChanged() }
    }

    func delete(_ note: NoteModel) {
        notes.removeAll { $0.id == note.id }
        markChanged()
    }

    /// Writes pending changes right away (used on quit and by tests).
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard hasUnsavedChanges else { return }
        do {
            try persistence.save(notes.map(\.record))
            hasUnsavedChanges = false
        } catch {
            Log.store.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func markChanged() {
        hasUnsavedChanges = true
        saveTask?.cancel()
        let delay = saveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }
}
