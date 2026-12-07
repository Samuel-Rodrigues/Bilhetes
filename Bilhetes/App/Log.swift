import Foundation
import os

/// Loggers for `log stream --predicate 'subsystem == "<bundle id>"'`.
nonisolated enum Log {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.samuelrodrigues.Bilhetes"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let store = Logger(subsystem: subsystem, category: "store")
    static let windows = Logger(subsystem: subsystem, category: "windows")
    static let sync = Logger(subsystem: subsystem, category: "sync")
}
