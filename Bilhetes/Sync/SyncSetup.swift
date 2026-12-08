import CloudKit
import Foundation
import os

/// Where notes are stored and which iCloud zone they sync with, from the launch arguments.
///
/// The installed app uses the real folder and the "Notas" zone. In Debug,
/// `-debugStoreDirectory <pasta>` uses another folder and turns sync off, unless
/// `-debugSyncZone <nome>` is also given: then it syncs with the zone "Teste-<nome>",
/// which the real notes never touch.
enum SyncSetup {
    static let zoneName = "Notas"

    static var persistence: NotePersistence {
        #if DEBUG
        if let path = UserDefaults.standard.string(forKey: "debugStoreDirectory") {
            return NotePersistence(directory: URL(fileURLWithPath: path, isDirectory: true))
        }
        #endif
        return .standard()
    }

    /// `nil` when sync is off for this run.
    static var syncZoneName: String? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "debugStoreDirectory") != nil {
            return UserDefaults.standard.string(forKey: "debugSyncZone").map { "Teste-\($0)" }
        }
        #endif
        return zoneName
    }

    /// `Bilhetes --delete-test-zone -debugStoreDirectory <pasta> -debugSyncZone <nome>` (Debug):
    /// deletes the test zone "Teste-<nome>" from iCloud (never the real "Notas" zone).
    static func runDeleteTestZone() -> Never {
        #if DEBUG
        guard let zone = syncZoneName, zone.hasPrefix("Teste-") else {
            print("--delete-test-zone só apaga zonas de teste (Teste-<nome>)")
            exit(2)
        }
        Task {
            let database = CKContainer(identifier: CloudProbe.containerIdentifier).privateCloudDatabase
            do {
                try await database.deleteRecordZone(withID: CKRecordZone.ID(zoneName: zone, ownerName: CKCurrentUserDefaultName))
                print("Zona \(zone) apagada")
                exit(0)
            } catch {
                print("Não foi possível apagar \(zone): \(error.localizedDescription)")
                exit(1)
            }
        }
        RunLoop.main.run()
        exit(0)
        #else
        exit(2)
        #endif
    }

    /// `Bilhetes --sync-once -debugStoreDirectory <pasta> -debugSyncZone <nome>` (Debug):
    /// syncs that folder once (fetch, then send), prints its notes and exits. Acts as
    /// "another Mac" in tests.
    static func runSyncOnce() -> Never {
        #if DEBUG
        guard let zone = syncZoneName, zone != zoneName else {
            print("--sync-once precisa de -debugStoreDirectory e -debugSyncZone")
            exit(2)
        }
        Task { @MainActor in
            let persistence = persistence
            try? FileManager.default.createDirectory(at: persistence.directory, withIntermediateDirectories: true)
            let store = NoteStore(persistence: persistence)
            let sync = CloudSync(store: store, zoneName: zone, directory: persistence.directory)
            sync.start(automatic: false)
            await sync.syncNow()
            await sync.backfillIfNeeded()
            // `-debugAppendLine <texto>` edits the first note like typing would.
            if let line = UserDefaults.standard.string(forKey: "debugAppendLine"), let note = store.notes.first {
                store.setText(note.text + "\n" + line, of: note)
            }
            await sync.syncNow()
            store.saveNow()
            print(sync.status.menuTitle)
            for note in store.notes {
                print("NOTA  \(note.title) | \(note.color.rawValue)\(note.isPinned ? " | fixada" : "")")
            }
            for note in store.trash {
                print("LIXO  \(note.title)")
            }
            exit(0)
        }
        RunLoop.main.run()
        exit(0)
        #else
        print("--sync-once só existe no build Debug")
        exit(2)
        #endif
    }
}
