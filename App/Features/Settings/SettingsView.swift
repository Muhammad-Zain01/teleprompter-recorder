import SwiftUI
import TeleprompterCore

/// The Settings window (⌘,): save folder, video, countdown, appearance and shortcuts.
struct SettingsView: View {
    enum Tab: String, CaseIterable {
        case general, teleprompter, shortcuts
    }

    let app: AppState
    var initialTab = Tab.general

    @State private var tab: Tab?

    private var selected: Tab { tab ?? initialTab }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            SegmentedTabs(
                options: Tab.allCases.map { PickerOption(value: $0, label: $0.rawValue.capitalized) },
                selection: selected
            ) { tab = $0 }

            ScrollView {
                VStack(spacing: Theme.Spacing.m) {
                    switch selected {
                    case .general: GeneralSettings(app: app)
                    case .teleprompter: PrompterTextControls(app: app)
                    case .shortcuts: ShortcutSettings(app: app)
                    }
                }
            }
        }
        .padding(Theme.Spacing.l)
        .frame(width: Theme.Layout.settingsWidth, height: Theme.Layout.settingsHeight)
        .foregroundStyle(Theme.Palette.textPrimary)
        .background(Theme.Palette.background)
        .onDisappear { app.hotkeys.isTesting = false }
    }
}

private struct GeneralSettings: View {
    let app: AppState

    var body: some View {
        Panel(title: "Save folder") {
            Text(app.settings.value.saveFolder.path(percentEncoded: false))
                .font(Theme.TextStyle.body)
                .foregroundStyle(Theme.Palette.textSecondary)
                .textSelection(.enabled)
            HStack(spacing: Theme.Spacing.s) {
                Button("Choose…") {
                    if let folder = app.system.chooseFolder(startingAt: app.settings.value.saveFolder) {
                        app.library.changeSaveFolder(to: folder)
                    }
                }
                Button("Use default") { app.library.changeSaveFolder(to: nil) }
                    .disabled(app.settings.value.saveFolderPath == nil)
                Button("Show in Finder") { app.showSaveFolder() }
            }
            .buttonStyle(.theme(.secondary))
            .disabled(app.recorder.isBusy)
            Text("Each new topic makes a folder with its name here. Topics you already have are not moved.")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
        Panel(title: "Video and recording") {
            ThemePicker(
                title: "Countdown",
                options: AppSettings.countdownChoices.map {
                    PickerOption(value: $0, label: $0 == 0 ? "Off" : "\($0) seconds")
                },
                selection: app.settings.value.countdownSeconds
            ) { app.settings.value.countdownSeconds = $0 }
            ResolutionPicker(app: app)
            if app.capture.formats.isEmpty {
                Text("Open the Record screen once to load your camera's choices.")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            AudioFormatPicker(app: app)
        }
    }
}

/// J: change shortcuts, test them and see clashes.
private struct ShortcutSettings: View {
    let app: AppState

    private var hotkeys: any HotkeyServicing { app.hotkeys }

    var body: some View {
        Panel(title: "Global shortcuts") {
            Text("They work while another app is in front. They are on while a topic is open, the "
                + "teleprompter is showing or you are recording.")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)

            ForEach(ShortcutAction.allCases) { row($0) }

            ThemeSwitch(title: "Test mode: press a shortcut and its row lights up", isOn: hotkeys.isTesting) {
                hotkeys.isTesting = $0
            }
            HStack(spacing: Theme.Spacing.s) {
                Button("Use suggested ⌃⌥⌘") { app.settings.value.customShortcuts = [:] }
                Button("Use original ⌥⌘") {
                    app.settings.value.customShortcuts = Dictionary(
                        uniqueKeysWithValues: ShortcutAction.allCases.map { ($0.rawValue, $0.originalShortcut) }
                    )
                }
            }
            .buttonStyle(.theme(.secondary))
            Text("The app can't see every shortcut used by other apps.")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    private func row(_ action: ShortcutAction) -> some View {
        let shortcut = app.settings.value.shortcuts[action] ?? action.suggestedShortcut
        let wasPressed = hotkeys.isTesting && hotkeys.lastPressed == action
        return VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack {
                Text(action.title)
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(wasPressed ? Theme.Palette.success : Theme.Palette.textPrimary)
                if wasPressed {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Palette.success)
                }
                Spacer()
                ShortcutField(shortcut: shortcut, label: action.title) {
                    app.isEditingShortcut = $0
                } onChange: {
                    app.settings.value.customShortcuts[action.rawValue] = $0
                }
            }
            ForEach(warnings(action, shortcut), id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.TextStyle.caption)
                    .foregroundStyle(Theme.Palette.warning)
            }
        }
    }

    private func warnings(_ action: ShortcutAction, _ shortcut: Shortcut) -> [String] {
        var warnings: [String] = []
        let others = ShortcutRules.duplicates(of: action, in: app.settings.value.shortcuts)
        if !others.isEmpty {
            warnings.append("Also used for: \(others.map(\.title).joined(separator: ", "))")
        }
        if app.system.isSystemShortcut(shortcut) {
            warnings.append("macOS already uses this shortcut")
        }
        if let use = ShortcutRules.commonClash(for: shortcut) {
            warnings.append("Often used for \(use)")
        }
        if hotkeys.failedActions.contains(action) && others.isEmpty {
            warnings.append("macOS could not register this shortcut")
        }
        return warnings
    }
}
