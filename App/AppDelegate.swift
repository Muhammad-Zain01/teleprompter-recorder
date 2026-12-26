import AppKit

/// App lifecycle events that SwiftUI does not cover.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var app: AppState?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The app is light only. Floating overlays set their own dark look.
        NSApp.appearance = NSAppearance(named: .aqua)
        guard let app else { return }
        Task {
            #if DEBUG
            if await SelfTest.runIfRequested(app) { return }
            if await CameraStressTest.runIfRequested(app) { return }
            #endif
            await app.start()
            #if DEBUG
            DebugLaunch.apply(to: app)
            #endif
        }
    }

    /// B4: save when you switch to another app.
    func applicationWillResignActive(_ notification: Notification) {
        app?.library.saveNow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        app?.library.saveNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let app else { return .terminateNow }

        // H12: ask before quitting during a recording.
        if app.recorder.isBusy {
            guard confirm(
                "A recording is in progress",
                "Quitting stops the recording and saves it first.",
                keep: "Keep Recording", leave: "Stop and Quit"
            ) else { return .terminateCancel }

            // Cancel for now, save the take, then quit again.
            Task {
                await app.recorder.stopAndWait()
                sender.terminate(nil)
            }
            return .terminateCancel
        }

        if !app.library.saveNow() {
            let quit = confirm(
                "Your latest changes are not saved",
                "The topic file could not be written. If you quit now, those changes are lost.",
                keep: "Don’t Quit", leave: "Quit Anyway"
            )
            return quit ? .terminateNow : .terminateCancel
        }
        return .terminateNow
    }

    /// Returns `true` if you chose to leave. The safe choice is the default button.
    private func confirm(_ title: String, _ message: String, keep: String, leave: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: keep)
        alert.addButton(withTitle: leave)
        return alert.runModal() == .alertSecondButtonReturn
    }
}
