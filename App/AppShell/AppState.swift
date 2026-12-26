import Observation
import SwiftUI
import TeleprompterCore

enum AppScreen: String, CaseIterable, Identifiable {
    case home, editor, record

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Topics"
        case .editor: "Editor"
        case .record: "Record"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "square.grid.2x2"
        case .editor: "list.bullet.rectangle"
        case .record: "video"
        }
    }
}

/// An error to show you. All screens report errors this way.
struct AppAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

/// State and services shared by every window. This is where they are connected.
@Observable
final class AppState {
    var screen = AppScreen.home
    var alert: AppAlert?
    /// While you type a new shortcut, the global ones are released.
    var isEditingShortcut = false

    let settings: SettingsModel
    let capture: any CaptureServicing
    let hotkeys: any HotkeyServicing
    let system: any SystemServicing
    let library: TopicLibrary
    let recorder: RecordingCoordinator
    let prompter: PrompterController
    let teleprompter: TeleprompterWindowController
    let cameraPanel: CameraPanelController
    let panelLink: PanelLink

    init(
        settings: SettingsModel,
        capture: any CaptureServicing,
        hotkeys: any HotkeyServicing,
        system: any SystemServicing
    ) {
        self.settings = settings
        self.capture = capture
        self.hotkeys = hotkeys
        self.system = system
        let library = TopicLibrary(settings: settings, system: system)
        self.library = library
        recorder = RecordingCoordinator(capture: capture, library: library, settings: settings, system: system)
        prompter = PrompterController(library: library, settings: settings)
        teleprompter = TeleprompterWindowController(settings: settings)
        cameraPanel = CameraPanelController(settings: settings, capture: capture)
        panelLink = PanelLink(prompter: teleprompter, camera: cameraPanel, settings: settings)
        connect()
    }

    /// The app with the real camera, windows, shortcuts and files.
    static func live() -> AppState {
        let settings = SettingsModel(store: SettingsStore())
        return AppState(
            settings: settings,
            capture: CaptureService(settings: settings),
            hotkeys: CarbonHotkeyService(),
            system: MacSystemService()
        )
    }

    private func connect() {
        library.onError = { [weak self] in self?.report($0, title: $1) }
        library.isLocked = { [recorder] in recorder.isBusy }
        library.onSelectionChange = { [prompter] in prompter.reset() }
        recorder.onPreparing = { [prompter] in prompter.reset() }
        recorder.onRecordingStarted = { [prompter] in prompter.recordingStarted() }
        recorder.onRecordingEnded = { [prompter] in prompter.pause() }
        hotkeys.onPress = { [weak self] in self?.perform($0) }
        teleprompter.canUnlock = { [hotkeys] in hotkeys.registeredActions.contains(.toggleClickThrough) }
        teleprompter.makeContent = { [unowned self] in AnyView(TeleprompterView(app: self)) }
        teleprompter.onScroll = { [prompter] in prompter.moveText(by: $0) }
        cameraPanel.makeContent = { [unowned self] in AnyView(FloatingCameraView(app: self)) }
    }

    /// Called once the app has launched.
    func start() async {
        refreshShortcuts()
        await library.reopenLast()
        if library.current != nil, screen == .home { screen = .editor }
    }

    // MARK: - Shortcuts (J)

    private var needsShortcuts: Bool {
        guard !isEditingShortcut else { return false }
        return library.current != nil || teleprompter.isVisible || recorder.isBusy || hotkeys.isTesting
    }

    /// Registers or releases the global shortcuts, and runs again whenever that changes.
    private func refreshShortcuts() {
        withObservationTracking {
            hotkeys.apply(settings.value.shortcuts, isActive: needsShortcuts)
        } onChange: { [weak self] in
            Task { @MainActor in self?.refreshShortcuts() }
        }
    }

    func perform(_ action: ShortcutAction) {
        switch action {
        case .toggleRecording:
            if library.current == nil && !recorder.isBusy {
                recorder.message = "Open a topic before recording with the shortcut."
            } else {
                recorder.toggle()
            }
        case .togglePauseRecording: recorder.togglePause()
        case .toggleText: prompter.togglePlay()
        case .nextBullet: prompter.move(by: 1)
        case .previousBullet: prompter.move(by: -1)
        case .fasterText: prompter.changeSpeed(steps: 1)
        case .slowerText: prompter.changeSpeed(steps: -1)
        case .nextSection: recorder.selectSection(by: 1)
        case .previousSection: recorder.selectSection(by: -1)
        case .toggleTeleprompter: teleprompter.toggleVisibility()
        case .toggleClickThrough:
            if teleprompter.isVisible { teleprompter.setClickThrough(!teleprompter.isClickThrough) }
        }
    }

    func shortcutLabel(_ action: ShortcutAction) -> String {
        settings.value.shortcuts[action]?.label ?? action.suggestedShortcut.label
    }

    // MARK: - Errors and folders

    func report(_ error: any Error, title: String) {
        Log.app.error("\(title, privacy: .public): \(error.localizedDescription)")
        alert = AppAlert(title: title, message: error.localizedDescription)
    }

    /// Creates the folder if needed, then shows it in Finder (A5).
    func openFolder(_ folder: URL) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            system.revealInFinder(folder)
        } catch {
            report(error, title: "The folder could not be opened")
        }
    }

    func showSaveFolder() {
        openFolder(settings.value.saveFolder)
    }
}
