import CloudKit
import Foundation
import os

/// Sync status shown in the Bilhetes › Sincronização menu.
nonisolated enum SyncStatus: Equatable, Sendable {
    case starting
    case noAccount
    case syncing
    case upToDate(Date)
    case failed(String)

    var menuTitle: String {
        switch self {
        case .starting: "Sincronização: iniciando…"
        case .noAccount: "Sincronização: sem conta do iCloud"
        case .syncing: "Sincronização: sincronizando…"
        case .upToDate(let date): "Sincronizado às \(date.formatted(date: .omitted, time: .shortened))"
        case .failed(let message): "Sincronização: erro (\(message))"
        }
    }
}

/// Keeps the notes in step with iCloud through `CKSyncEngine`: one "Note" record per
/// note in a zone of the private database. See docs/PLANO.md, "Sincronização".
@MainActor
final class CloudSync: CKSyncEngineDelegate {
    private let store: NoteStore
    private let zoneID: CKRecordZone.ID
    private let stateURL: URL
    private var file: CloudSyncFile
    private var engine: CKSyncEngine?
    private var database: CKDatabase?

    /// Raise when a synced field is added. An older version that received a change skipped
    /// the fields it did not know, and the engine will not fetch that change again; so the
    /// first launch of a newer version reads every note once more (`backfillIfNeeded`).
    /// 2: the note's group (08/12/2026).
    static let fieldsVersion = 2

    /// Changes from other Macs, for the windows.
    var onRemoteChanges: ([RemoteChange]) -> Void = { _ in }
    var onStatusChange: (SyncStatus) -> Void = { _ in }
    /// Called once, when the sync started at launch has finished (or found no account).
    var onFirstSyncFinished: () -> Void = {}
    private(set) var status: SyncStatus = .starting {
        didSet {
            if status != oldValue { onStatusChange(status) }
        }
    }

    init(store: NoteStore, zoneName: String, directory: URL) {
        self.store = store
        zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
        stateURL = CloudEnvironment.current.stateURL(in: directory)
        // Builds before 07/12/2026 kept the (development) state in sync.json.
        let legacy = directory.appendingPathComponent("sync.json")
        if CloudEnvironment.current == .development,
           !FileManager.default.fileExists(atPath: stateURL.path),
           FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.moveItem(at: legacy, to: stateURL)
        }
        Log.sync.info("CloudKit environment: \(CloudEnvironment.current.rawValue, privacy: .public)")
        let saved = CloudSyncFile.load(from: stateURL)
        if let saved, saved.zoneName == zoneName {
            file = saved
        } else {
            file = CloudSyncFile(zoneName: zoneName, engineState: nil, systemFields: [:])
        }
    }

    /// `automatic: false` (command-line runs) only syncs when `syncNow()` is called.
    func start(automatic: Bool = true) {
        let container = CKContainer(identifier: CloudProbe.containerIdentifier)
        var configuration = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: file.engineState,
            delegate: self
        )
        configuration.automaticallySync = automatic
        let engine = CKSyncEngine(configuration)
        self.engine = engine
        database = container.privateCloudDatabase

        if file.engineState == nil {
            // First run on this Mac (or after a reset): create the zone and send every note.
            Log.sync.info("First sync: sending \(self.store.allNotes.count) note(s)")
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
            enqueueAllNotes()
            // Everything is fetched from scratch anyway: no need to read the notes again.
            file.fieldsVersion = Self.fieldsVersion
            file.save(to: stateURL)
        }
        store.onSyncableChange = { [weak self] change in
            self?.enqueue(change)
        }
        if automatic {
            Task {
                await refreshAccountStatus()
                await backfillIfNeeded()
                onFirstSyncFinished()
                onFirstSyncFinished = {}
            }
        }
    }

    /// Fetches and sends now (menu "Sincronizar Agora", app activation).
    func syncNow() async {
        guard let engine else { return }
        status = .syncing
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
            status = .upToDate(.now)
        } catch {
            Log.sync.error("Sync failed: \(error.localizedDescription, privacy: .public)")
            status = (error as? CKError)?.code == .notAuthenticated ? .noAccount : .failed(Self.describe(error))
        }
    }

    /// Reads every note in the zone once and applies it, for fields an older version of the
    /// app skipped (see `fieldsVersion`). Tries again at the next launch if it fails.
    func backfillIfNeeded() async {
        guard (file.fieldsVersion ?? 1) < Self.fieldsVersion, let database else { return }
        do {
            var token: CKServerChangeToken?
            var count = 0
            var moreComing = true
            while moreComing {
                let changes = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
                for result in changes.modificationResultsByID.values {
                    if case .success(let modification) = result {
                        apply(remote: modification.record)
                        count += 1
                    }
                }
                token = changes.changeToken
                moreComing = changes.moreComing
            }
            Log.sync.info("Read all \(count) note(s) again for fields of version \(Self.fieldsVersion)")
        } catch let error as CKError where error.code == .zoneNotFound {
            // Nothing on the server yet: nothing to read.
        } catch {
            Log.sync.error("Reading all notes again failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        file.fieldsVersion = Self.fieldsVersion
        file.save(to: stateURL)
    }

    // MARK: Local changes

    private func enqueue(_ change: SyncChange) {
        guard let engine else { return }
        switch change {
        case .save(let id):
            engine.state.add(pendingRecordZoneChanges: [.saveRecord(NoteCloudRecord.recordID(for: id, zoneID: zoneID))])
        case .delete(let id):
            let recordID = NoteCloudRecord.recordID(for: id, zoneID: zoneID)
            engine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            // A note never sent (e.g. blank) has nothing on the server to delete.
            if file.systemFields[id.uuidString] != nil {
                engine.state.add(pendingRecordZoneChanges: [.deleteRecord(recordID)])
            }
        }
    }

    private func enqueueAllNotes() {
        for note in store.allNotes {
            enqueue(.save(note.id))
        }
    }

    private func hasPendingSave(_ id: UUID) -> Bool {
        let recordID = NoteCloudRecord.recordID(for: id, zoneID: zoneID)
        return engine?.state.pendingRecordZoneChanges.contains(.saveRecord(recordID)) ?? false
    }

    /// The record to send for a note, or `nil` to drop the pending change (note gone).
    /// Blank notes are sent too, so a new card shows up on the other Macs right away.
    private func record(for recordID: CKRecord.ID) -> CKRecord? {
        guard let id = UUID(uuidString: recordID.recordName), let note = store.anyNote(id: id) else {
            engine?.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            return nil
        }
        let saved = file.systemFields[id.uuidString].flatMap(NoteCloudRecord.record(fromSystemFields:))
        let record = saved ?? CKRecord(recordType: NoteCloudRecord.recordType, recordID: recordID)
        NoteCloudRecord.write(note.synced, to: record)
        return record
    }

    private func remember(_ record: CKRecord) {
        file.systemFields[record.recordID.recordName] = NoteCloudRecord.systemFields(of: record)
        file.save(to: stateURL)
    }

    private func forget(_ recordID: CKRecord.ID) {
        file.systemFields[recordID.recordName] = nil
        file.save(to: stateURL)
    }

    // MARK: Remote changes

    private func apply(remote record: CKRecord) {
        guard record.recordID.zoneID == zoneID, let remote = NoteCloudRecord.note(from: record) else { return }
        // A fetch also returns the version this Mac just saved. It is not news, and treating
        // it as another Mac's while a newer local edit is pending made a conflict copy in the
        // Trash. Same change tag as the one we keep: already known, skip it.
        // Without a pending local edit, applying a known version again is harmless (and it is
        // how `backfillIfNeeded` fills in fields an older version skipped).
        let known = file.systemFields[record.recordID.recordName]
            .flatMap(NoteCloudRecord.record(fromSystemFields:))?.recordChangeTag
        if hasPendingSave(remote.id), let tag = record.recordChangeTag, tag == known {
            return
        }
        remember(record)
        let result = store.applyRemote(remote, localHasPendingChanges: hasPendingSave(remote.id))
        for id in result.toSend {
            enqueue(.save(id))
        }
        if !result.changes.isEmpty {
            onRemoteChanges(result.changes)
        }
    }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            file.engineState = update.stateSerialization
            file.save(to: stateURL)

        case .accountChange(let change):
            handleAccountChange(change)

        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions where deletion.zoneID == zoneID {
                // The zone was removed on the server (e.g. iCloud data reset): local notes are
                // the truth, so create it again and send everything.
                Log.sync.notice("Zone deleted on the server: sending all notes again")
                file.systemFields.removeAll()
                file.save(to: stateURL)
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
                enqueueAllNotes()
            }

        case .fetchedRecordZoneChanges(let changes):
            for modification in changes.modifications {
                apply(remote: modification.record)
            }
            var removed: [RemoteChange] = []
            for deletion in changes.deletions where deletion.recordID.zoneID == zoneID {
                forget(deletion.recordID)
                if let id = UUID(uuidString: deletion.recordID.recordName),
                   let change = store.applyRemoteDeletion(id: id) {
                    removed.append(change)
                }
            }
            if !removed.isEmpty {
                onRemoteChanges(removed)
            }

        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords {
                remember(record)
            }
            for recordID in sent.deletedRecordIDs {
                forget(recordID)
            }
            for failure in sent.failedRecordSaves {
                handleFailedSave(failure, syncEngine: syncEngine)
            }

        case .willFetchChanges, .willSendChanges:
            status = .syncing

        case .didFetchChanges, .didSendChanges:
            if syncEngine.state.pendingRecordZoneChanges.isEmpty {
                status = .upToDate(.now)
            }

        case .sentDatabaseChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges:
            break

        @unknown default:
            break
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
            await self.record(for: recordID)
        }
    }

    private func handleFailedSave(_ failure: CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave, syncEngine: CKSyncEngine) {
        let recordID = failure.record.recordID
        switch failure.error.code {
        case .serverRecordChanged:
            // Changed on another Mac since our last fetch: merge, then send again if we won.
            guard let serverRecord = failure.error.serverRecord else { return }
            apply(remote: serverRecord)

        case .zoneNotFound:
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
            forget(recordID)
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .unknownItem:
            // Deleted on the server: send it again as a new record.
            forget(recordID)
            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable,
             .notAuthenticated, .operationCancelled, .requestRateLimited:
            // The engine retries these by itself.
            break

        default:
            Log.sync.error("Save of a note failed: \(failure.error.localizedDescription, privacy: .public)")
            status = .failed(Self.describe(failure.error))
        }
    }

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) {
        switch change.changeType {
        case .signIn:
            Log.sync.info("Signed in to iCloud: sending all notes")
            enqueueAllNotes()
            status = .syncing
        case .signOut:
            // Local notes stay; sync stops until an account is back.
            Log.sync.info("Signed out of iCloud: sync paused, notes kept")
            file.systemFields.removeAll()
            file.save(to: stateURL)
            status = .noAccount
        case .switchAccounts:
            Log.sync.info("iCloud account changed: notes kept and sent to the new account")
            file.systemFields.removeAll()
            file.save(to: stateURL)
            enqueueAllNotes()
        @unknown default:
            break
        }
    }

    private func refreshAccountStatus() async {
        let container = CKContainer(identifier: CloudProbe.containerIdentifier)
        let accountStatus = try? await container.accountStatus()
        if accountStatus != .available {
            status = .noAccount
        } else if status == .starting {
            await syncNow()
        }
    }

    private static func describe(_ error: Error) -> String {
        let message = error.localizedDescription
        return message.count > 60 ? String(message.prefix(60)) + "…" : message
    }
}
