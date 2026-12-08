import Foundation

/// The part of a note shared between Macs. Window placement (frame, bubble, collapsed)
/// stays on each Mac.
nonisolated struct SyncedNote: Equatable, Sendable {
    var id: UUID
    var createdAt: Date
    var updatedAt: Date
    /// Last change that syncs (text, color, pin, Trash); decides conflicts.
    var changedAt: Date
    var document: NoteDocument
    var color: NoteColor
    var isPinned: Bool
    var deletedAt: Date?
    /// Group the note belongs to (`nil`: none). Older versions do not send it.
    var group: String? = nil
}

/// What to do when a note changed on another Mac while this Mac also has unsent changes.
nonisolated enum SyncMerge {
    struct Outcome: Equatable {
        /// Version that stays as the note.
        var winner: SyncedNote
        /// `true` when this Mac's version won (it must be sent again over the server's).
        var localWins: Bool
        /// The losing version, kept as a new note in the Trash when its text differs.
        var losingCopy: SyncedNote?
    }

    /// Without unsent local changes the remote version simply wins. Otherwise the version
    /// changed last wins (ties go to the remote one, which is already on the server).
    static func merge(
        local: SyncedNote,
        remote: SyncedNote,
        localHasPendingChanges: Bool,
        copyID: UUID,
        now: Date
    ) -> Outcome {
        guard localHasPendingChanges else {
            return Outcome(winner: remote, localWins: false, losingCopy: nil)
        }
        let localWins = local.changedAt > remote.changedAt
        let winner = localWins ? local : remote
        let loser = localWins ? remote : local
        guard loser.document != winner.document, !loser.document.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return Outcome(winner: winner, localWins: localWins, losingCopy: nil)
        }
        let copy = SyncedNote(
            id: copyID,
            createdAt: now,
            updatedAt: loser.updatedAt,
            changedAt: now,
            document: loser.document,
            color: loser.color,
            isPinned: false,
            deletedAt: now,
            group: loser.group
        )
        return Outcome(winner: winner, localWins: localWins, losingCopy: copy)
    }
}
