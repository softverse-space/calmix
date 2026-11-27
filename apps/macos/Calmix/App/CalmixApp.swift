import AppKit
import SwiftUI

@main
struct CalmixApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            SettingsView(model: delegate.model, updates: delegate.updates)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updates = UpdateController()
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // Visual checks without audio: render the popover to PNG files and quit.
        if let directory = SnapshotRenderer.directory(from: CommandLine.arguments) {
            SnapshotRenderer.run(into: directory)
            return
        }
        #endif
        // One instance only. Two global taps capture each other (spike 2).
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0 != .current }
        if let other = others.first {
            other.activate()
            NSApp.terminate(nil)
            return
        }
        model.start()
        statusItem = StatusItemController(model: model)
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.audio.shutdown()
        model.saveNow()
    }
}
