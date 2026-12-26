#if DEBUG
import AVFoundation
import Observation
import TeleprompterCore

/// A pretend camera for SwiftUI previews and the self-test. It never touches real hardware.
/// It follows the same states as the real recorder and writes small generated videos.
@Observable
final class SimulatedCaptureService: CaptureServicing {
    var cameraAccess = CaptureAccess.granted
    var microphoneAccess = CaptureAccess.granted
    var cameras = [CaptureDeviceInfo(id: "cam", name: "Simulated camera", isBuiltIn: true)]
    var microphones = [CaptureDeviceInfo(id: "mic", name: "Simulated microphone", isBuiltIn: true)]
    var selectedCameraID: String? = "cam"
    var selectedMicrophoneID: String? = "mic"
    var formats = [VideoFormatChoice(formatIndex: 0, width: 640, height: 360, frameRate: 30)]
    var selectedFormat: VideoFormatChoice?
    var phase = RecordingPhase.idle
    var recordedSeconds = 0.0
    var previewSource: CameraPreviewSource? { nil }
    var videoSize = CGSize(width: 1920, height: 1080)
    var configurationVersion = 0
    var isPreviewReady = false
    var micLevel: MicLevel? = MicLevel(averageDecibels: -22, peakDecibels: -12)
    var micWarning: MicLevelMonitor.Warning?
    var micTest = MicTestState.idle
    var cameraEffects: [String] = []
    var microphoneMode: String?
    var notice: String?

    @ObservationIgnored private var onFinish: ((RecordingOutcome) -> Void)?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored private var pauseCount = 0
    @ObservationIgnored private var clock: Task<Void, Never>?

    func refreshAccess() {}
    func requestAccess() async {}
    func startPreview(for user: PreviewUser) async { isPreviewReady = true }
    func stopPreview(for user: PreviewUser) {}
    func selectCamera(_ id: String) async { selectedCameraID = id }
    func selectMicrophone(_ id: String) async { selectedMicrophoneID = id }
    func selectFormat(_ choice: VideoFormatChoice?) async { selectedFormat = choice }
    func runMicTest() {}

    func record(to url: URL, onFinish: @escaping (RecordingOutcome) -> Void) -> Bool {
        guard phase.canStart else { return false }
        self.url = url
        self.onFinish = onFinish
        pauseCount = 0
        recordedSeconds = 0
        phase.apply(.startRequested)
        clock = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(100))
            self?.phase.apply(.started)
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                if self?.phase == .recording { self?.recordedSeconds += 0.05 }
            }
        }
        return true
    }

    func togglePause() {
        let pausing = phase.canPause
        guard pausing || phase.canResume else { return }
        phase.apply(pausing ? .pauseRequested : .resumeRequested)
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            if phase.apply(pausing ? .paused : .resumed), pausing { pauseCount += 1 }
        }
    }

    /// As if the camera was unplugged while recording.
    func loseDevice() {
        finishRecording(problem: "The camera was disconnected.")
    }

    func stopRecording() {
        finishRecording(problem: nil)
    }

    private func finishRecording(problem: String?) {
        guard phase.canStop, let url else { return }
        phase.apply(.stopRequested)
        clock?.cancel()
        let seconds = min(max(recordedSeconds, 0.3), 2)
        Task {
            try? await SyntheticMovie.write(to: url, seconds: seconds)
            phase.apply(.finished)
            let outcome = RecordingOutcome(
                url: url, problem: problem, fileWasSaved: true, neverStarted: false, pauseCount: pauseCount
            )
            onFinish?(outcome)
        }
    }
}

/// Writes a short, plain video file.
enum SyntheticMovie {
    static func write(to url: URL, seconds: Double) async throws {
        let width = 320
        let height = 180
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        let frames = Int(seconds * 30)
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            if let buffer {
                // A gray that changes over time, so pictures from the video differ.
                CVPixelBufferLockBaseAddress(buffer, [])
                if let base = CVPixelBufferGetBaseAddress(buffer) {
                    memset(base, Int32(60 + frame % 150), CVPixelBufferGetDataSize(buffer))
                }
                CVPixelBufferUnlockBaseAddress(buffer, [])
                adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30))
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(frames), timescale: 30))
        await writer.finishWriting()
    }
}

/// Shortcuts that are never registered, for previews.
@Observable
final class PreviewHotkeyService: HotkeyServicing {
    var failedActions: Set<ShortcutAction> = []
    var registeredActions: Set<ShortcutAction> = []
    var lastPressed: ShortcutAction?
    var isTesting = false
    @ObservationIgnored var onPress: ((ShortcutAction) -> Void)?
    func apply(_ shortcuts: [ShortcutAction: Shortcut], isActive: Bool) {}
}

extension AppState {
    /// Pretend services, for SwiftUI previews.
    static func preview() -> AppState {
        let defaults = UserDefaults(suiteName: "com.teleprompterrecorder.preview") ?? .standard
        let settings = SettingsModel(store: SettingsStore(defaults: defaults))
        return AppState(
            settings: settings, capture: SimulatedCaptureService(),
            hotkeys: PreviewHotkeyService(), system: MacSystemService()
        )
    }
}
#endif
