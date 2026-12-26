import SwiftUI
import TeleprompterCore

/// The right side of the Record screen: takes, camera, sound and teleprompter.
struct RecordInspector: View {
    enum Tab: String, CaseIterable {
        case takes, camera, sound, text
    }

    let app: AppState
    @Binding var tab: Tab

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            SegmentedTabs(
                options: Tab.allCases.map { PickerOption(value: $0, label: $0.rawValue.capitalized) },
                selection: tab
            ) { tab = $0 }

            ScrollView {
                VStack(spacing: Theme.Spacing.m) {
                    switch tab {
                    case .takes: takes
                    case .camera: CameraSettingsPanels(app: app)
                    case .sound: SoundSettingsPanel(app: app)
                    case .text:
                        PrompterWindowControls(app: app)
                        PrompterTextControls(app: app)
                    }
                }
            }
        }
    }

    @ViewBuilder private var takes: some View {
        if let section = app.library.selectedSection {
            TakesListView(app: app, sectionID: section.id)
        } else if app.library.current == nil {
            TestRecordingsPanel(app: app)
        } else {
            Text("Add a section in the editor first.")
                .font(Theme.TextStyle.body)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
    }
}

private struct TestRecordingsPanel: View {
    let app: AppState

    @State private var playing: URL?

    var body: some View {
        Panel(title: "Test recordings") {
            if app.recorder.testRecordings.isEmpty {
                Text("None yet. With no topic open, recordings are saved here.")
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(Theme.Palette.textSecondary)
            }
            ForEach(app.recorder.testRecordings.prefix(10), id: \.self) { url in
                ListRow(systemImage: "play.rectangle", title: url.deletingPathExtension().lastPathComponent) {
                    playing = url
                }
                .disabled(app.recorder.isBusy)
            }
            Button("Show in Finder") {
                app.openFolder(app.recorder.testFolder)
            }
            .buttonStyle(.theme(.secondary))
        }
        .onAppear { app.recorder.loadTestRecordings() }
        .sheet(item: $playing) { url in
            PlayerSheet(title: url.lastPathComponent, url: url)
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// E1, E5–E7, E3, E4, K6
struct CameraSettingsPanels: View {
    let app: AppState

    private var capture: any CaptureServicing { app.capture }
    private var settings: SettingsModel { app.settings }

    var body: some View {
        Panel {
            ThemePicker(
                title: "Camera",
                options: capture.cameras.map { PickerOption(value: $0.id, label: $0.name) },
                selection: capture.selectedCameraID
            ) { id in Task { await capture.selectCamera(id) } }
            .disabled(app.recorder.locksDevices)

            ResolutionPicker(app: app)
        }
        Panel(title: "Preview (never changes the video)") {
            ThemeSwitch(title: "Mirror the preview", isOn: settings.value.mirrorsPreview) {
                settings.value.mirrorsPreview = $0
            }
            ThemePicker(
                title: "Framing guides",
                options: [
                    PickerOption(value: FramingGuides.none, label: "Off"),
                    PickerOption(value: .vertical, label: "9:16"),
                    PickerOption(value: .wide, label: "16:9"),
                    PickerOption(value: .both, label: "Both")
                ],
                selection: settings.value.framingGuides
            ) { settings.value.framingGuides = $0 }
        }
        Panel(title: "Floating camera") {
            ThemeSwitch(title: "Show", isOn: app.cameraPanel.isVisible) { isOn in
                isOn ? app.cameraPanel.show() : app.cameraPanel.hide()
            }
            SegmentedTabs(
                options: PreviewShape.allCases.map { PickerOption(value: $0, label: $0.rawValue.capitalized) },
                selection: settings.value.previewShape
            ) { app.cameraPanel.setShape($0) }
            ThemeSwitch(title: "Move with the teleprompter", isOn: app.panelLink.isOn) {
                app.panelLink.setOn($0)
            }
        }
    }
}

struct ResolutionPicker: View {
    let app: AppState

    var body: some View {
        ThemePicker(
            title: "Resolution and frame rate",
            options: [PickerOption(value: VideoFormatChoice.automaticID, label: "Chosen by macOS")]
                + app.capture.formats.map { PickerOption(value: $0.id, label: $0.label) },
            selection: app.capture.selectedFormat?.id ?? VideoFormatChoice.automaticID
        ) { id in
            Task { await app.capture.selectFormat(app.capture.formats.first { $0.id == id }) }
        }
        .disabled(app.recorder.locksDevices || app.capture.formats.isEmpty)
    }
}

struct AudioFormatPicker: View {
    let app: AppState

    var body: some View {
        ThemePicker(
            title: "Audio in the saved file",
            options: [
                PickerOption(value: false, label: "Standard"),
                PickerOption(value: true, label: "Lossless (bigger files)")
            ],
            selection: app.settings.value.useLosslessAudio
        ) { app.settings.value.useLosslessAudio = $0 }
        .disabled(app.recorder.locksDevices)
    }
}

/// F1–F5
private struct SoundSettingsPanel: View {
    let app: AppState

    private var capture: any CaptureServicing { app.capture }

    var body: some View {
        Panel {
            ThemePicker(
                title: "Microphone",
                options: capture.microphones.map { PickerOption(value: $0.id, label: $0.name) },
                selection: capture.selectedMicrophoneID
            ) { id in Task { await capture.selectMicrophone(id) } }
            .disabled(app.recorder.locksDevices)

            LevelMeter(average: capture.micLevel?.average ?? 0, peak: capture.micLevel?.peak ?? 0)
            if let warning = capture.micWarning {
                Banner(text: warning.message)
            }

            Button(testTitle, systemImage: "waveform") { capture.runMicTest() }
                .buttonStyle(.theme(.secondary))
                .disabled(capture.micTest != .idle || app.recorder.isBusy || !capture.isPreviewReady)

            AudioFormatPicker(app: app)

            if let mode = capture.microphoneMode {
                Banner(text: "macOS Mic Mode is set to \(mode). It can change your voice. "
                    + "Choose Standard in Control Center.")
            }
            Text("This app adds no filters, noise removal or volume changes.")
                .font(Theme.TextStyle.caption)
                .foregroundStyle(Theme.Palette.textSecondary)
        }
    }

    private var testTitle: String {
        switch capture.micTest {
        case .idle: "Record a 5-second test"
        case let .recording(secondsLeft): "Speak now… \(secondsLeft)"
        case .playing: "Playing it back…"
        }
    }
}
