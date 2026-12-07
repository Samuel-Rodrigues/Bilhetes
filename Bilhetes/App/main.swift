import AppKit
import os

// Custom entry point: when the app hosts the unit tests it runs a bare
// NSApplication (no menu, no note windows, the real notes file is never touched).

if CommandLine.arguments.contains("--cloud-check") {
    CloudProbe.runFromCommandLine()
}
if CommandLine.arguments.contains("--delete-test-zone") {
    SyncSetup.runDeleteTestZone()
}
if CommandLine.arguments.contains("--sync-once") {
    SyncSetup.runSyncOnce()
}

let application = NSApplication.shared

if TestHostDetector.isHostingTests(environment: ProcessInfo.processInfo.environment) {
    Log.app.info("Running as unit-test host: no windows")
    application.setActivationPolicy(.accessory)
} else {
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.regular)
}
application.run()
