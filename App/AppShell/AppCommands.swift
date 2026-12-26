import SwiftUI
import TeleprompterCore

/// The app's menu bar menus.
struct AppCommands: Commands {
    let app: AppState

    var body: some Commands {
        CommandMenu("Go") {
            ForEach(Array(AppScreen.allCases.enumerated()), id: \.element) { index, screen in
                Button(screen.title) { app.screen = screen }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
        }
        CommandMenu("Recording") {
            RecordingMenuItems(app: app)
        }
        CommandMenu("Teleprompter") {
            TeleprompterMenuItems(app: app)
        }
    }
}

struct RecordingMenuItems: View {
    let app: AppState

    var body: some View {
        Button(app.recorder.isBusy ? "Stop and Save Recording" : "Start Recording") {
            app.recorder.toggle()
        }
        .disabled(!app.recorder.isBusy && !app.recorder.canStart)
        Button("Retake") { app.recorder.retake() }
            .disabled(!app.recorder.canRetake)
        Button(app.capture.phase == .paused ? "Resume Recording" : "Pause Recording") {
            app.recorder.togglePause()
        }
        .disabled(!app.capture.phase.canPause && !app.capture.phase.canResume)
    }
}

/// Shared by the app menu and the menu bar icon.
struct TeleprompterMenuItems: View {
    let app: AppState

    private var windows: TeleprompterWindowController { app.teleprompter }

    var body: some View {
        Button(windows.isVisible ? "Hide Teleprompter" : "Show Teleprompter") {
            windows.toggleVisibility()
        }
        Button("Back to Notch") { windows.backToNotch() }
        Button("Free Mode") { windows.setFreeMode(true) }
            .disabled(!windows.isVisible || windows.isFreeMode)
        Button(windows.isClickThrough ? "Unlock Teleprompter" : "Lock Click-Through") {
            windows.setClickThrough(!windows.isClickThrough)
        }
        .disabled(!windows.isVisible)
        Divider()
        Button(app.cameraPanel.isVisible ? "Close Camera Preview" : "Open Camera Preview") {
            app.cameraPanel.toggleVisibility()
        }
    }
}

/// The small icon at the top of the screen. It is the safe way to unlock click-through (C9).
struct MenuBarContent: View {
    let app: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        RecordingMenuItems(app: app)
        Divider()
        TeleprompterMenuItems(app: app)
        Divider()
        Button("Open Main Window") {
            openWindow(id: TeleprompterRecorderApp.mainWindowID)
            NSApp.activate()
        }
        Button("Quit \(AppInfo.displayName)") { NSApp.terminate(nil) }
    }
}
