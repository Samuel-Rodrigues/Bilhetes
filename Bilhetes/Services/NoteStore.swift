import CoreGraphics
import Foundation
import Observation
import os

/// Live, observable note used by the windows and views. Mutated only through `NoteStore`.
@Observable
final class NoteModel: Identifiable {
    let id: UUID
    let createdAt: Date
    fileprivate(set) var updatedAt: Date
    fileprivate(set) var document: NoteDocument
    /// Plain text of `document`, kept for titles and the bubble's initial.
    fileprivate(set) var text: String
    fileprivate(set) var color: NoteColor
    fileprivate(set) var isPinned: Bool
    fileprivate(set) var frame: CGRect
    fileprivate(set) var isCollapsed: Bool
    fileprivate(set) var bubbleOrigin: CGPoint?

    init(record: NoteRecord) {
        id = record.id
        createdAt = record.createdAt
        updatedAt = record.updatedAt
        document = record.document
        text = record.text
        color = record.color
        isPinned = record.isPinned
        frame = record.frame.cgRect
        isCollapsed = record.isCollapsed
        bubbleOrigin = record.bubbleOrigin?.cgPoint
    }

    var record: NoteRecord {
        NoteRecord(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            document: document,
            color: color,
            isPinned: isPinned,
            frame: StoredRect(frame),
            isCollapsed: isCollapsed,
            bubbleOrigin: bubbleOrigin.map(StoredPoint.init)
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

    /// First letter or digit of the text, shown on the bubble.
    var initial: String {
        guard let character = text.first(where: { $0.isLetter || $0.isNumber }) else { return "" }
        return String(character).uppercased()
    }

    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Mutations (only `NoteStore` calls these)

extension NoteModel {
    /// Returns `true` when something changed.
    fileprivate func apply(document newDocument: NoteDocument, at date: Date) -> Bool {
        guard newDocument != document else { return false }
        document = newDocument
        text = newDocument.plainText
        updatedAt = date
        return true
    }

    fileprivate func apply(frame newFrame: CGRect) -> Bool {
        guard newFrame != frame else { return false }
        frame = newFrame
        return true
    }

    fileprivate func apply(color newColor: NoteColor, at date: Date) -> Bool {
        guard newColor != color else { return false }
        color = newColor
        updatedAt = date
        return true
    }

    fileprivate func apply(collapsed newValue: Bool) -> Bool {
        guard newValue != isCollapsed else { return false }
        isCollapsed = newValue
        return true
    }

    fileprivate func apply(bubbleOrigin newValue: CGPoint) -> Bool {
        guard newValue != bubbleOrigin else { return false }
        bubbleOrigin = newValue
        return true
    }

    /// Pinning is a window setting, not an edit: `updatedAt` stays.
    fileprivate func apply(pinned newValue: Bool) -> Bool {
        guard newValue != isPinned else { return false }
        isPinned = newValue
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
    @ObservationIgnored private let preferences: UserDefaults

    private static let lastColorKey = "lastNoteColor"

    init(persistence: NotePersistence, preferences: UserDefaults = .standard) {
        self.persistence = persistence
        self.preferences = preferences
        notes = persistence.load().map(NoteModel.init(record:))
        Log.store.info("Loaded \(self.notes.count) note(s)")
    }

    /// Color for new notes: the last one the user picked.
    var lastColor: NoteColor {
        preferences.string(forKey: Self.lastColorKey).flatMap(NoteColor.init(rawValue:)) ?? .yellow
    }

    func note(id: UUID) -> NoteModel? {
        notes.first { $0.id == id }
    }

    @discardableResult
    func createNote(frame: CGRect, color: NoteColor? = nil, now: Date = .now) -> NoteModel {
        let record = NoteRecord(createdAt: now, updatedAt: now, color: color ?? lastColor, frame: StoredRect(frame))
        let note = NoteModel(record: record)
        notes.append(note)
        markChanged()
        return note
    }

    func setDocument(_ document: NoteDocument, of note: NoteModel, now: Date = .now) {
        if note.apply(document: document, at: now) { markChanged() }
    }

    /// Replaces the content with unformatted text (used by tests).
    func setText(_ text: String, of note: NoteModel, now: Date = .now) {
        setDocument(NoteDocument(plainText: text), of: note, now: now)
    }

    func setFrame(_ frame: CGRect, of note: NoteModel) {
        if note.apply(frame: frame) { markChanged() }
    }

    func setColor(_ color: NoteColor, of note: NoteModel, now: Date = .now) {
        preferences.set(color.rawValue, forKey: Self.lastColorKey)
        if note.apply(color: color, at: now) { markChanged() }
    }

    func setPinned(_ pinned: Bool, of note: NoteModel) {
        if note.apply(pinned: pinned) { markChanged() }
    }

    /// Collapsing and moving the bubble are window settings, not edits.
    func setCollapsed(_ collapsed: Bool, of note: NoteModel) {
        if note.apply(collapsed: collapsed) { markChanged() }
    }

    func setBubbleOrigin(_ origin: CGPoint, of note: NoteModel) {
        if note.apply(bubbleOrigin: origin) { markChanged() }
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
