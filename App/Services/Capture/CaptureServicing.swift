import AVFoundation
import Observation
import TeleprompterCore

/// Lets a preview connect to the camera safely. See `CaptureEngine.changePreview`.
struct CameraPreviewSource {
    let change: (@escaping @MainActor @Sendable (AVCaptureSession) -> Void) -> Void
}

/// What the rest of the app can see and do with the camera, microphone and recorder.
protocol CaptureServicing: AnyObject, Observable {
    var cameraAccess: CaptureAccess { get }
    var microphoneAccess: CaptureAccess { get }
    var cameras: [CaptureDeviceInfo] { get }
    var microphones: [CaptureDeviceInfo] { get }
    var selectedCameraID: String? { get }
    var selectedMicrophoneID: String? { get }
    /// The formats of the chosen camera.
    var formats: [VideoFormatChoice] { get }
    /// `nil` lets macOS choose.
    var selectedFormat: VideoFormatChoice? { get }

    var phase: RecordingPhase { get }
    var recordedSeconds: Double { get }
    var previewSource: CameraPreviewSource? { get }
    /// The size of the picture from the camera.
    var videoSize: CGSize { get }
    /// Changes whenever the session is set up again, so previews can update.
    var configurationVersion: Int { get }
    var isPreviewReady: Bool { get }

    var micLevel: MicLevel? { get }
    var micWarning: MicLevelMonitor.Warning? { get }
    var micTest: MicTestState { get }
    var cameraEffects: [String] { get }
    var microphoneMode: String? { get }
    /// Something you should know, such as a device that disappeared (G5).
    var notice: String? { get set }

    func refreshAccess()
    func requestAccess() async
    func startPreview(for user: PreviewUser) async
    func stopPreview(for user: PreviewUser)
    func selectCamera(_ id: String) async
    func selectMicrophone(_ id: String) async
    func selectFormat(_ choice: VideoFormatChoice?) async

    /// Starts recording into a new file. Returns `false` if it could not even try.
    /// `onFinish` is called once, when the file is closed.
    func record(to url: URL, onFinish: @escaping (RecordingOutcome) -> Void) -> Bool
    func togglePause()
    func stopRecording()
    func runMicTest()
}
