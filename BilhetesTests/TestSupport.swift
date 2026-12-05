import Foundation
@testable import Bilhetes

/// Fresh temporary folder per test, removed when the value goes away.
final class TemporaryDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("BilhetesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    var persistence: NotePersistence { NotePersistence(directory: url) }

    /// Preferences that never touch the app's real defaults.
    let preferences = UserDefaults(suiteName: "BilhetesTests-\(UUID().uuidString)")!

    @MainActor
    func makeStore() -> NoteStore {
        NoteStore(persistence: persistence, preferences: preferences)
    }
}

/// Whole seconds, since ISO 8601 dates are stored without fractions.
func date(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSince1970: 1_780_000_000 + seconds)
}

func sampleRecord(text: String = "Comprar pão", seconds: TimeInterval = 0) -> NoteRecord {
    NoteRecord(
        createdAt: date(seconds),
        updatedAt: date(seconds + 60),
        text: text,
        color: .blue,
        isPinned: true,
        frame: StoredRect(x: 100, y: 200, width: 240, height: 220)
    )
}
