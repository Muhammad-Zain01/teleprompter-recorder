import SwiftUI
import TeleprompterCore

/// What the recording is doing, worded the same way everywhere (H5).
struct RecordingStatus {
    let app: AppState

    private var capture: any CaptureServicing { app.capture }
    private var recorder: RecordingCoordinator { app.recorder }

    var isSaving: Bool { recorder.isFinishing || (recorder.isBusy && capture.phase == .saving) }
    /// Recording or paused, so it can be paused, resumed or stopped.
    var isRunning: Bool { recorder.isBusy && capture.phase.canStop && !isSaving }
    var isPaused: Bool { capture.phase == .paused || capture.phase == .resuming }
    var canTogglePause: Bool { isRunning && (capture.phase.canPause || capture.phase.canResume) }

    var badge: StatusBadge.Kind? {
        guard recorder.isBusy else { return nil }
        return switch capture.phase {
        case .recording, .pausing: .recording
        case .paused, .resuming: .paused
        case .idle, .starting, .saving: nil
        }
    }

    var phaseText: String {
        if recorder.countdownRemaining != nil { return "Get ready" }
        if isSaving { return "Saving…" }
        guard recorder.isBusy else { return "Ready" }
        return switch capture.phase {
        case .idle, .starting: "Starting…"
        case .recording: "Recording"
        case .pausing: "Pausing…"
        case .paused: "Paused"
        case .resuming: "Resuming…"
        case .saving: "Saving…"
        }
    }

    /// Recorded time, without the pauses.
    var timeText: String {
        // Until the recording really starts, the camera still holds the last take's time.
        let hasStarted = recorder.isBusy && (capture.phase != .idle || recorder.isFinishing)
        let total = hasStarted ? Int(capture.recordedSeconds) : 0
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var color: Color {
        switch badge {
        case .recording: Theme.Palette.record
        case .paused: Theme.Palette.warning
        default: recorder.isBusy ? Theme.Palette.accentInk : Theme.Palette.textTertiary
        }
    }

    /// What the next take is for.
    var target: String {
        let library = app.library
        guard let topic = library.topic else { return "Test recording, no topic open" }
        let id = recorder.activeSectionID ?? library.selectedSectionID
        guard let id, let position = topic.position(of: id), let section = topic.section(id) else {
            return "Add a section first"
        }
        return "\(position). \(section.title)"
    }
}

/// A status light. It pulses gently while recording, unless Reduce Motion is on.
struct LiveDot: View {
    let color: Color
    let isPulsing: Bool

    @State private var isDimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: Theme.Control.statusDot, height: Theme.Control.statusDot)
            .opacity(isPulsing && isDimmed ? Theme.Opacity.disabled : 1)
            .onChange(of: isPulsing, initial: true) {
                guard isPulsing, !reduceMotion else {
                    isDimmed = false
                    return
                }
                withAnimation(Theme.Motion.pulse) { isDimmed = true }
            }
            .accessibilityHidden(true)
    }
}
