import AppKit
import SwiftUI
import TeleprompterCore

/// Camera preview, recording buttons, and settings (E, F, G, H).
struct RecordView: View {
    let app: AppState

    @State private var tab = RecordInspector.Tab.takes

    private var capture: any CaptureServicing { app.capture }
    private var recorder: RecordingCoordinator { app.recorder }
    private var library: TopicLibrary { app.library }

    private var isAllowed: Bool {
        capture.cameraAccess == .granted && capture.microphoneAccess == .granted
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.l) {
            VStack(spacing: Theme.Spacing.m) {
                topBar
                banners
                if isAllowed {
                    preview
                    LevelMeter(average: capture.micLevel?.average ?? 0, peak: capture.micLevel?.peak ?? 0)
                    TransportBar(app: app)
                    if let saved = recorder.lastSaved, isStillListed(saved) {
                        SavedRecordingCard(app: app, saved: saved)
                    }
                } else {
                    PermissionView(app: app)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            RecordInspector(app: app, tab: $tab)
                .frame(width: Theme.Layout.inspectorWidth)
        }
        .padding(Theme.Spacing.l)
        .task { await capture.startPreview(for: .recordScreen) }
        .onDisappear { capture.stopPreview(for: .recordScreen) }
        // You may have changed permission in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            let wasAllowed = isAllowed
            capture.refreshAccess()
            if !wasAllowed && isAllowed { Task { await capture.startPreview(for: .recordScreen) } }
        }
    }

    /// False once the take was deleted, or you opened another topic.
    private func isStillListed(_ saved: SavedRecording) -> Bool {
        guard let takeID = saved.takeID else { return library.current == nil }
        return library.topic?.takes.contains { $0.id == takeID } == true
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: Theme.Spacing.s) {
            if library.topic != nil, recorder.isBusy {
                // It can't change now, but you should still see what you are recording.
                Text(RecordingStatus(app: app).target)
                    .font(Theme.TextStyle.heading)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: Theme.Control.height, alignment: .leading)
            } else if let topic = library.topic {
                ThemePicker(
                    title: "Section",
                    options: topic.activeSections.enumerated().map {
                        PickerOption(value: $0.element.id, label: "\($0.offset + 1). \($0.element.title)")
                    },
                    selection: library.selectedSectionID,
                    placeholder: "Add a section in the editor",
                    showsTitle: false
                ) { library.selectedSectionID = $0 }
            } else {
                Text("No topic is open, so this is a test recording.")
                    .font(Theme.TextStyle.body)
                    .foregroundStyle(Theme.Palette.textSecondary)
                Button("Open a topic") { app.screen = .home }
                    .buttonStyle(.theme(.secondary))
                Spacer(minLength: 0)
            }
            FloatingWindowButtons(app: app)
        }
    }

    @ViewBuilder private var banners: some View {
        if let message = recorder.message {
            Banner(text: message) { recorder.message = nil }
        }
        if let notice = capture.notice {
            Banner(text: notice) { capture.notice = nil }
        }
        if let notice = library.notice {
            Banner(kind: .info, text: notice) { library.notice = nil }
        }
        if !capture.cameraEffects.isEmpty {
            Banner(text: "These camera effects will be saved into your video: "
                + "\(capture.cameraEffects.joined(separator: ", ")). Turn them off from the "
                + "video icon in the menu bar.")
        }
    }

    // MARK: - Preview

    private var videoAspect: Double {
        capture.videoSize.width / max(capture.videoSize.height, 1)
    }

    private var preview: some View {
        ZStack(alignment: .topLeading) {
            Theme.Palette.stage
            if let source = capture.previewSource, capture.isPreviewReady {
                CameraPreviewView(
                    source: source, configurationVersion: capture.configurationVersion,
                    isMirrored: app.settings.value.mirrorsPreview, corner: Theme.Corner.large
                )
                .accessibilityLabel("Live camera preview")
                FramingGuidesOverlay(guides: app.settings.value.framingGuides, videoAspect: videoAspect)
            } else if recorder.countdownRemaining == nil {
                Image(systemName: "video.slash")
                    .font(Theme.TextStyle.title)
                    .foregroundStyle(Theme.Palette.textTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("No camera picture")
            }
            if let remaining = recorder.countdownRemaining {
                Text("\(remaining)")
                    .font(Theme.TextStyle.countdown)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Palette.stage.opacity(Theme.Opacity.scrim))
                    .contentTransition(.numericText())
                    .accessibilityLabel("Recording starts in \(remaining)")
            }
            if recorder.isBusy, let badge {
                RecordingBadge(kind: badge).padding(Theme.Spacing.m)
            }
        }
        // Text over the black picture needs the light-on-dark colors.
        .environment(\.colorScheme, .dark)
        .aspectRatio(videoAspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Corner.large))
        .themeAnimation(value: recorder.countdownRemaining)
    }

    private var badge: StatusBadge.Kind? { RecordingStatus(app: app).badge }
}

/// H5: a badge that gently pulses while recording (K7).
private struct RecordingBadge: View {
    let kind: StatusBadge.Kind

    @State private var isDimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        StatusBadge(kind: kind)
            .opacity(isDimmed && kind == .recording ? Theme.Opacity.pressed : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Theme.Motion.pulse) { isDimmed = true }
            }
    }
}

/// Record, pause, retake and next, always in the same place (H3, H5, H7, H8).
private struct TransportBar: View {
    let app: AppState

    private var capture: any CaptureServicing { app.capture }
    private var recorder: RecordingCoordinator { app.recorder }
    private var status: RecordingStatus { RecordingStatus(app: app) }

    private var hasNextSection: Bool {
        guard let topic = app.library.topic, let id = app.library.selectedSectionID else { return false }
        return topic.section(after: id, by: 1) != nil
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            RecordButton(isRecording: recorder.isBusy, label: recordLabel) { recorder.toggle() }
                .disabled(status.isSaving || (!recorder.isBusy && (!recorder.canStart || !capture.isPreviewReady)))
            HStack(spacing: Theme.Spacing.xs) {
                RoundButton(
                    systemName: status.isPaused ? "play.fill" : "pause.fill",
                    label: status.isPaused ? "Resume recording" : "Pause recording",
                    caption: status.isPaused ? "Resume" : "Pause",
                    kind: status.isPaused ? .primary : .plain, size: Theme.Control.transportButton
                ) { recorder.togglePause() }
                .disabled(!status.canTogglePause)

                RoundButton(
                    systemName: "arrow.counterclockwise", label: retakeLabel,
                    caption: "Retake", size: Theme.Control.transportButton
                ) { recorder.retake() }
                .disabled(!recorder.canRetake || !capture.isPreviewReady)

                RoundButton(
                    systemName: "forward.end.fill",
                    label: status.isRunning ? "Stop, save and go to the next section" : "Next section",
                    caption: "Next", size: Theme.Control.transportButton
                ) {
                    status.isRunning ? recorder.stop(goToNextSection: true) : recorder.selectSection(by: 1)
                }
                .disabled(!hasNextSection || (recorder.isBusy && !status.isRunning))
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: Theme.Spacing.xxs) {
                Text(status.timeText)
                    .font(Theme.TextStyle.timer)
                    .foregroundStyle(recorder.isBusy ? Theme.Palette.textPrimary : Theme.Palette.textTertiary)
                HStack(spacing: Theme.Spacing.xs) {
                    LiveDot(color: status.color, isPulsing: status.badge == .recording)
                    Text(status.phaseText)
                        .font(Theme.TextStyle.caption)
                        .foregroundStyle(Theme.Palette.textSecondary)
                }
            }
            .fixedSize()
        }
        .padding(Theme.Spacing.m)
        .cardBackground(corner: Theme.Corner.large)
        .themeAnimation(value: capture.phase)
    }

    private var recordLabel: String {
        if status.isRunning { return "Stop and save" }
        return recorder.isBusy ? "Cancel" : "Record a new take"
    }

    private var retakeLabel: String {
        if recorder.isBusy { return "Drop this try and start over" }
        guard let take = recorder.currentTake else { return "Record a take first" }
        return "Record \(take.displayName) again. The old video goes to the Trash"
    }
}

private struct PermissionView: View {
    let app: AppState

    private var capture: any CaptureServicing { app.capture }

    var body: some View {
        EmptyState(systemImage: "video.slash", title: title, message: message) {
            if capture.cameraAccess == .denied {
                Button("Open Camera settings") { app.system.openPrivacySettings(.camera) }
                    .buttonStyle(.theme(.primary))
            }
            if capture.microphoneAccess == .denied {
                Button("Open Microphone settings") { app.system.openPrivacySettings(.microphone) }
                    .buttonStyle(.theme(.primary))
            }
            if capture.cameraAccess == .notAsked || capture.microphoneAccess == .notAsked {
                Button("Allow camera and microphone") { Task { await capture.requestAccess() } }
                    .buttonStyle(.theme(.primary))
            }
        }
    }

    private var isDenied: Bool {
        capture.cameraAccess == .denied || capture.microphoneAccess == .denied
    }

    private var title: String {
        isDenied ? "Access is turned off" : "Camera and microphone access"
    }

    private var message: String {
        isDenied
            ? "In System Settings, open Privacy & Security, then Camera or Microphone, and turn on this app. Then quit and open the app again."
            : "The app needs both to show a preview and record. Videos stay on this Mac."
    }
}
