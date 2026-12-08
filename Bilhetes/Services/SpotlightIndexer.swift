import CoreSpotlight
import Foundation
import os
import UniformTypeIdentifiers

/// Puts the notes in the Mac's Spotlight: title, text and edit date. Opening a result
/// brings up the note's card (`AppDelegate.application(_:continue:restorationHandler:)`).
/// Notes in the Trash and blank notes are left out. Runs a short while after each save.
/// Off with `-debugStoreDirectory`, so test notes never reach the real Spotlight.
final class SpotlightIndexer {
    static let domain = "com.samuelrodrigues.Bilhetes.notes"
    static let delay: Duration = .seconds(2)

    private let store: NoteStore
    private var pending: Task<Void, Never>?
    /// What is in the index: note id → indexed text and group (so unchanged notes are skipped).
    private var indexed: [UUID: String]?

    static var isEnabled: Bool {
        UserDefaults.standard.string(forKey: "debugStoreDirectory") == nil && CSSearchableIndex.isIndexingAvailable()
    }

    init(store: NoteStore) {
        self.store = store
    }

    /// Updates the index after `delay` (restarted by every call).
    func scheduleUpdate() {
        guard Self.isEnabled else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled else { return }
            await self?.update()
        }
    }

    private func update() async {
        let index = CSSearchableIndex.default()
        let notes = store.notes.filter { !$0.isBlank }
        let current = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, Self.signature(of: $0)) })
        do {
            if indexed == nil {
                // First run after launch: start from a clean index for this app's notes.
                try await index.deleteSearchableItems(withDomainIdentifiers: [Self.domain])
                indexed = [:]
            }
            let previous = indexed ?? [:]
            let removed = previous.keys.filter { current[$0] == nil }.map(\.uuidString)
            let changed = notes.filter { previous[$0.id] != Self.signature(of: $0) }
            if !removed.isEmpty {
                try await index.deleteSearchableItems(withIdentifiers: removed)
            }
            if !changed.isEmpty {
                try await index.indexSearchableItems(changed.map(Self.item(for:)))
            }
            indexed = current
            if !removed.isEmpty || !changed.isEmpty {
                Log.app.info("Spotlight: \(changed.count) note(s) indexed, \(removed.count) removed")
            }
        } catch {
            Log.app.error("Spotlight indexing failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func signature(of note: NoteModel) -> String {
        "\(note.group ?? "")\u{1}\(note.text)"
    }

    private static func item(for note: NoteModel) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = note.title
        attributes.contentDescription = note.summary
        attributes.textContent = note.text
        attributes.contentModificationDate = note.updatedAt
        attributes.contentCreationDate = note.createdAt
        if let group = note.group {
            attributes.keywords = [group]
            attributes.containerTitle = group
        }
        return CSSearchableItem(uniqueIdentifier: note.id.uuidString, domainIdentifier: domain, attributeSet: attributes)
    }

    /// The note a Spotlight result points to.
    static func noteID(in activity: NSUserActivity) -> UUID? {
        guard activity.activityType == CSSearchableItemActionType,
              let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return nil }
        return UUID(uuidString: identifier)
    }
}
