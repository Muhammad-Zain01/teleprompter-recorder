import SwiftUI
import TeleprompterCore

/// The starting point of the app.
@main
struct TeleprompterRecorderApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var app: AppState

    init() {
        #if DEBUG
        let state = SelfTest.appState() ?? AppState.live()
        #else
        let state = AppState.live()
        #endif
        _app = State(initialValue: state)
        appDelegate.app = state
    }

    var body: some Scene {
        // `Window` (not `WindowGroup`) means there is only ever one main window.
        Window(AppInfo.displayName, id: Self.mainWindowID) {
            RootView(app: app)
                .preferredColorScheme(.light)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(Theme.WindowSize.initial)
        .commands { AppCommands(app: app) }

        Settings {
            SettingsView(app: app)
                .preferredColorScheme(.light)
        }

        MenuBarExtra {
            MenuBarContent(app: app)
        } label: {
            // Shows when a recording is running, even if another app is in front.
            Image(systemName: app.recorder.isBusy ? "record.circle.fill" : "text.viewfinder")
                .accessibilityLabel(AppInfo.displayName)
        }
    }
}
