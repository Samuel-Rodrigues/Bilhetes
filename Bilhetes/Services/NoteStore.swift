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
    /// Place in the order arranged on this Mac (see `NoteRecord.sortIndex`).
    fileprivate(set) var sortIndex: Double?
    /// Set while the note is in the Trash.
    fileprivate(set) var deletedAt: Date?
    /// Last change shared with other Macs.
    fileprivate(set) var changedAt: Date
    /// Group the note belongs to (`nil`: none). Shared with other Macs.
    fileprivate(set) var group: String?
    /// Bumped when the document is replaced by a version from another Mac, so an open
    /// editor reloads it.
    fileprivate(set) var remoteRevision = 0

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
        sortIndex = record.sortIndex
        deletedAt = record.deletedAt
        changedAt = record.changedAt
        group = record.group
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
            sortIndex: sortIndex,
            deletedAt: deletedAt,
            changedAt: changedAt,
            group: group
        )
    }

    var synced: SyncedNote {
        SyncedNote(
            id: id,
            createdAt: createdAt,
            updatedAt: updatedAt,
            changedAt: changedAt,
            document: document,
            color: color,
            isPinned: isPinned,
            deletedAt: deletedAt,
            group: group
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

    /// The lines after the title, joined by " · " (shown when hovering the bubble).
    var summary: String {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return String(lines.dropFirst().joined(separator: " · ").prefix(140))
    }

    /// When a note was last edited, as shown at the top of its card: "Hoje, 10:24",
    /// "Ontem, 18:02", or "8 de dez., 10:24".
    nonisolated static func editedLabel(for date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let locale = Locale(identifier: "pt_BR")
        let time = date.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
        )
        if calendar.isDate(date, inSameDayAs: now) {
            return "Hoje, \(time)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Ontem, \(time)"
        }
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated)
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return "\(date.formatted(style)), \(time)"
    }

    /// Short edit date for a list row, like the Notes app: the time today, "Ontem",
    /// the weekday within the last week ("seg."), else the day ("8 de dez.", with the year
    /// when it is not this year).
    nonisolated static func listDateLabel(for date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let locale = Locale(identifier: "pt_BR")
        let base = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(base.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
        }
        let startOfToday = calendar.startOfDay(for: now)
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Ontem"
        }
        if let weekAgo = calendar.date(byAdding: .day, value: -6, to: startOfToday), date >= weekAgo, date < startOfToday {
            return date.formatted(base.weekday(.abbreviated))
        }
        var style = base.day().month(.abbreviated)
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return date.formatted(style)
    }

    /// Second line of a mini card: the date and the start of the text after the title, or
    /// "Nenhum texto adicional" (as in Notes), so every row has the same two lines.
    nonisolated static func listLine(date: String, summary: String) -> String {
        "\(date)  \(summary.isEmpty ? "Nenhum texto adicional" : summary)"
    }

    /// First letter or digit of the text, shown on the bubble.
    var initial: String {
        guard let character = text.first(where: { $0.isLetter || $0.isNumber }) else { return "" }
        return String(character).uppercased()
    }

    /// Sort key of `NoteStore.bubbleOrder`: the arranged place, or the creation time for
    /// notes saved before new notes started going first (decision of 08/12/2026).
    var orderKey: Double {
        sortIndex ?? createdAt.timeIntervalSinceReferenceDate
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
        changedAt = date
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
        changedAt = date
        return true
    }

    fileprivate func apply(collapsed newValue: Bool, at date: Date) -> Bool {
        guard newValue != isCollapsed else { return false }
        isCollapsed = newValue
        return true
    }

    /// Pinning is a window setting, not an edit: `updatedAt` stays.
    /// Moving a note to another group is shared with other Macs but is not an edit of its text.
    fileprivate func apply(group newValue: String?, at date: Date) -> Bool {
        let cleaned = newValue.flatMap(NoteGroups.cleaned)
        guard cleaned != group else { return false }
        group = cleaned
        changedAt = date
        return true
    }

    fileprivate func apply(pinned newValue: Bool, at date: Date) -> Bool {
        guard newValue != isPinned else { return false }
        isPinned = newValue
        changedAt = date
        return true
    }

    /// Takes the shared fields of a version from another Mac. Returns whether the document changed.
    fileprivate func apply(remote: SyncedNote) -> Bool {
        let documentChanged = remote.document != document
        if documentChanged {
            document = remote.document
            text = remote.document.plainText
            remoteRevision += 1
        }
        updatedAt = remote.updatedAt
        changedAt = remote.changedAt
        color = remote.color
        isPinned = remote.isPinned
        group = remote.group
        if deletedAt != nil, remote.deletedAt == nil {
            isCollapsed = false
        }
        deletedAt = remote.deletedAt
        return documentChanged
    }

    fileprivate convenience init(synced: SyncedNote) {
        self.init(record: NoteRecord(
            id: synced.id,
            createdAt: synced.createdAt,
            updatedAt: synced.updatedAt,
            document: synced.document,
            color: synced.color,
            isPinned: synced.isPinned,
            frame: StoredRect(.zero),
            deletedAt: synced.deletedAt,
            changedAt: synced.changedAt,
            group: synced.group
        ))
    }
}

/// A change that must go to iCloud.
nonisolated enum SyncChange: Equatable, Sendable {
    case save(UUID)
    case delete(UUID)
}

/// How a change from another Mac affected the notes on this Mac.
enum RemoteChange {
    /// A note that did not exist here (its frame is `.zero` until the windows place it).
    case inserted(NoteModel)
    /// An existing note took the other Mac's version.
    case updated(NoteModel, wasInTrash: Bool)
    case removed(NoteModel)
}

/// Owns the notes and saves them to disk a short while after each change.
///
/// Deleted notes go to `trash` and stay there until deleted permanently from the Trash
/// window; blank notes skip the Trash. Both lists are saved in the same file.
@Observable
final class NoteStore {
    /// Notes on screen (expanded or as bubbles).
    private(set) var notes: [NoteModel]
    /// Notes in the Trash, most recently deleted first.
    private(set) var trash: [NoteModel]

    @ObservationIgnored private let persistence: NotePersistence
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private(set) var hasUnsavedChanges = false
    @ObservationIgnored var saveDelay: Duration = .milliseconds(500)
    @ObservationIgnored private let preferences: UserDefaults
    /// Called after the notes were written to disk (set by `AppDelegate` for Spotlight).
    @ObservationIgnored var onSaved: (() -> Void)?
    /// Called for every change that must reach other Macs (set by `CloudSync`).
    @ObservationIgnored var onSyncableChange: ((SyncChange) -> Void)?

    private static let lastColorKey = "lastNoteColor"

    init(persistence: NotePersistence, preferences: UserDefaults = .standard) {
        self.persistence = persistence
        self.preferences = preferences
        let all = persistence.load().map(NoteModel.init(record:))
        notes = all.filter { $0.deletedAt == nil }
        trash = Self.sortedTrash(all.filter { $0.deletedAt != nil })
        Log.store.info("Loaded \(self.notes.count) note(s), \(self.trash.count) in the Trash")
    }

    /// Color for new notes: the last one the user picked.
    var lastColor: NoteColor {
        preferences.string(forKey: Self.lastColorKey).flatMap(NoteColor.init(rawValue:)) ?? .yellow
    }

    func note(id: UUID) -> NoteModel? {
        notes.first { $0.id == id }
    }

    /// A note on screen or in the Trash.
    func anyNote(id: UUID) -> NoteModel? {
        notes.first { $0.id == id } ?? trash.first { $0.id == id }
    }

    var allNotes: [NoteModel] { notes + trash }

    @discardableResult
    func createNote(frame: CGRect, color: NoteColor? = nil, group: String? = nil, now: Date = .now) -> NoteModel {
        let record = NoteRecord(
            createdAt: now,
            updatedAt: now,
            color: color ?? lastColor,
            frame: StoredRect(frame),
            group: group.flatMap(NoteGroups.cleaned)
        )
        let note = NoteModel(record: record)
        note.sortIndex = topOrderKey
        notes.append(note)
        markChanged(sync: .save(note.id))
        return note
    }

    func setDocument(_ document: NoteDocument, of note: NoteModel, now: Date = .now) {
        if note.apply(document: document, at: now) { markChanged(sync: .save(note.id)) }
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
        if note.apply(color: color, at: now) { markChanged(sync: .save(note.id)) }
    }

    // MARK: Groups

    /// Groups of the notes on screen, alphabetical.
    var groups: [String] {
        NoteGroups.sorted(notes.compactMap(\.group))
    }

    func setGroup(_ group: String?, of note: NoteModel, now: Date = .now) {
        if note.apply(group: group, at: now) { markChanged(sync: .save(note.id)) }
    }

    /// Renames a group on every note in it (Trash included).
    func renameGroup(_ old: String, to new: String, now: Date = .now) {
        guard let new = NoteGroups.cleaned(new) else { return }
        for note in allNotes where NoteGroups.same(note.group, old) {
            setGroup(new, of: note, now: now)
        }
    }

    /// Takes every note out of a group (the notes stay, without a group).
    func removeGroup(_ name: String, now: Date = .now) {
        for note in allNotes where NoteGroups.same(note.group, name) {
            setGroup(nil, of: note, now: now)
        }
    }

    func setPinned(_ pinned: Bool, of note: NoteModel, now: Date = .now) {
        if note.apply(pinned: pinned, at: now) { markChanged(sync: .save(note.id)) }
    }

    /// Opening and closing a card is a window setting on this Mac, not an edit.
    func setCollapsed(_ collapsed: Bool, of note: NoteModel, now: Date = .now) {
        if note.apply(collapsed: collapsed, at: now) { markChanged() }
    }

    /// Every note has a bubble, in the order arranged on this Mac. A new note (made here or
    /// arriving from another Mac) goes first; reordering moves them anywhere.
    var bubbleOrder: [NoteModel] {
        notes.sorted { ($0.orderKey, $0.createdAt, $0.id.uuidString) < ($1.orderKey, $1.createdAt, $1.id.uuidString) }
    }

    /// Open cards, in the same order as their bubbles.
    var openOrder: [NoteModel] {
        bubbleOrder.filter { !$0.isCollapsed }
    }

    /// Puts `note` at `index` of `bubbleOrder` (reordering is a setting of this Mac, not an edit).
    func move(_ note: NoteModel, to index: Int) {
        move(note, to: index, among: bubbleOrder)
    }

    /// Puts `note` at `index` of `visible` (the notes of the group on screen, in order); the
    /// notes of other groups keep their places around them.
    func move(_ note: NoteModel, to index: Int, among visible: [NoteModel]) {
        var order = bubbleOrder
        guard let from = order.firstIndex(where: { $0.id == note.id }) else { return }
        order.remove(at: from)
        let others = visible.filter { $0.id != note.id }
        let clamped = min(max(index, 0), others.count)
        let position: Int
        if clamped < others.count, let next = order.firstIndex(where: { $0.id == others[clamped].id }) {
            position = next
        } else if let last = others.last, let previous = order.firstIndex(where: { $0.id == last.id }) {
            position = previous + 1
        } else {
            position = order.count
        }
        order.insert(note, at: position)
        var changed = false
        for (position, item) in order.enumerated() where item.sortIndex != Double(position) {
            item.sortIndex = Double(position)
            changed = true
        }
        if changed { markChanged() }
    }

    /// Moves a note to the Trash; a blank note is deleted instead. Returns `true` when
    /// the note went to the Trash.
    @discardableResult
    func moveToTrash(_ note: NoteModel, now: Date = .now) -> Bool {
        guard notes.contains(where: { $0.id == note.id }) else { return false }
        notes.removeAll { $0.id == note.id }
        if note.isBlank {
            markChanged(sync: .delete(note.id))
            return false
        }
        note.deletedAt = now
        note.changedAt = now
        trash = Self.sortedTrash(trash + [note])
        markChanged(sync: .save(note.id))
        return true
    }

    /// Brings a note back from the Trash, expanded. Returns `false` if it is not in the Trash.
    @discardableResult
    func restore(_ note: NoteModel, now: Date = .now) -> Bool {
        guard trash.contains(where: { $0.id == note.id }) else { return false }
        trash.removeAll { $0.id == note.id }
        note.deletedAt = nil
        note.changedAt = now
        note.isCollapsed = false
        notes.append(note)
        markChanged(sync: .save(note.id))
        return true
    }

    /// Deletes a note for good, from the screen or from the Trash.
    func deletePermanently(_ note: NoteModel) {
        notes.removeAll { $0.id == note.id }
        trash.removeAll { $0.id == note.id }
        markChanged(sync: .delete(note.id))
    }

    func emptyTrash() {
        guard !trash.isEmpty else { return }
        let removed = trash
        trash.removeAll()
        markChanged()
        for note in removed {
            onSyncableChange?(.delete(note.id))
        }
    }

    // MARK: Changes from other Macs

    /// Applies a version of a note that came from another Mac. `localHasPendingChanges`
    /// says whether this Mac has unsent changes to the same note (then `SyncMerge` decides).
    /// Returns what changed on screen and the notes that must be sent back (this Mac's
    /// winning version, or a conflict copy).
    func applyRemote(
        _ remote: SyncedNote,
        localHasPendingChanges: Bool,
        now: Date = .now
    ) -> (changes: [RemoteChange], toSend: [UUID]) {
        guard let local = anyNote(id: remote.id) else {
            let note = NoteModel(synced: remote)
            insert(note)
            markChanged()
            return ([.inserted(note)], [])
        }

        let outcome = SyncMerge.merge(
            local: local.synced,
            remote: remote,
            localHasPendingChanges: localHasPendingChanges,
            copyID: UUID(),
            now: now
        )
        var changes: [RemoteChange] = []
        var toSend: [UUID] = []
        if outcome.localWins {
            toSend.append(local.id)
        } else {
            let wasInTrash = local.deletedAt != nil
            _ = local.apply(remote: remote)
            if wasInTrash != (local.deletedAt != nil) {
                notes.removeAll { $0.id == local.id }
                trash.removeAll { $0.id == local.id }
                insert(local)
            }
            changes.append(.updated(local, wasInTrash: wasInTrash))
        }
        if let copy = outcome.losingCopy {
            let note = NoteModel(synced: copy)
            insert(note)
            changes.append(.inserted(note))
            toSend.append(note.id)
            Log.sync.notice("Conflict on a note: the other version went to the Trash")
        }
        markChanged()
        return (changes, toSend)
    }

    /// A note deleted for good on another Mac.
    func applyRemoteDeletion(id: UUID) -> RemoteChange? {
        guard let note = anyNote(id: id) else { return nil }
        notes.removeAll { $0.id == id }
        trash.removeAll { $0.id == id }
        markChanged()
        return .removed(note)
    }

    /// An order key before every note on screen: where a new note goes.
    private var topOrderKey: Double {
        (notes.map(\.orderKey).min() ?? 1) - 1
    }

    private func insert(_ note: NoteModel) {
        if note.deletedAt == nil {
            if note.sortIndex == nil { note.sortIndex = topOrderKey }
            notes.append(note)
        } else {
            trash = Self.sortedTrash(trash + [note])
        }
    }

    private static func sortedTrash(_ notes: [NoteModel]) -> [NoteModel] {
        notes.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    /// Writes pending changes right away (used on quit and by tests).
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard hasUnsavedChanges else { return }
        do {
            try persistence.save((notes + trash).map(\.record))
            hasUnsavedChanges = false
            onSaved?()
        } catch {
            Log.store.error("Save failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func markChanged(sync change: SyncChange? = nil) {
        if let change {
            onSyncableChange?(change)
        }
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
