@preconcurrency import AVFoundation

/// The only code that touches the capture session and the movie file.
///
/// Camera work is slow, so all of it runs on one background queue and never freezes the screen.
/// `@unchecked Sendable` is safe here because `queue` guards everything that changes.
///
/// It records exactly what the camera and microphone send. It adds no audio processing (F5).
nonisolated final class CaptureEngine: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    /// H11: how often the file is made safe to open after a crash.
    private static let fragmentSeconds = 5.0
    /// H9: macOS stops the recording before the disk gets this full.
    private static let minimumFreeBytes: Int64 = 1_000_000_000

    let session = AVCaptureSession()
    let events: AsyncStream<CaptureEvent>

    private let continuation: AsyncStream<CaptureEvent>.Continuation
    private let movieOutput = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "capture.session", qos: .userInitiated)
    private var errorObserver: (any NSObjectProtocol)?
    /// The file being recorded, from "start" until macOS says it is closed. Only used on `queue`.
    ///
    /// Do not use `movieOutput.isRecording` for this. Apple describes it as true only while new
    /// samples are being written, so it cannot be relied on while paused.
    private var openFile: URL?

    override init() {
        (events, continuation) = AsyncStream.makeStream(of: CaptureEvent.self)
        super.init()
        errorObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
        ) { [continuation] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            continuation.yield(.sessionProblem(error?.localizedDescription ?? "The camera stopped unexpectedly."))
        }
    }

    deinit {
        if let errorObserver { NotificationCenter.default.removeObserver(errorObserver) }
        continuation.finish()
    }

    // MARK: - Session

    /// Connects the chosen devices and starts the preview.
    /// Returns the size of the picture the camera is now sending.
    func run(cameraID: String?, microphoneID: String?, format: VideoFormatChoice?) async throws -> CGSize? {
        try await perform { [self] in
            guard openFile == nil else { return currentVideoSize() }
            var lockedCamera: AVCaptureDevice?
            // Held until the session runs, so macOS does not replace the chosen format.
            defer { lockedCamera?.unlockForConfiguration() }

            session.beginConfiguration()
            do {
                session.inputs.forEach { session.removeInput($0) }

                if let cameraID {
                    let camera = try addInput(deviceID: cameraID, kind: "camera")
                    if let format {
                        try camera.lockForConfiguration()
                        lockedCamera = camera
                        try apply(format, to: camera)
                    }
                }
                if let microphoneID {
                    _ = try addInput(deviceID: microphoneID, kind: "microphone")
                }
                if !session.outputs.contains(movieOutput) {
                    guard session.canAddOutput(movieOutput) else {
                        throw CaptureError.cannotUseDevice("movie recording")
                    }
                    session.addOutput(movieOutput)
                }
                movieOutput.movieFragmentInterval = CMTime(seconds: Self.fragmentSeconds, preferredTimescale: 600)
                movieOutput.minFreeDiskSpaceLimit = Self.minimumFreeBytes
            } catch {
                session.commitConfiguration()
                throw error
            }
            session.commitConfiguration()

            if !session.isRunning, !session.inputs.isEmpty { session.startRunning() }
            return currentVideoSize()
        }
    }

    /// Turns the camera off. Does nothing while a recording is open.
    func stop() {
        queue.async { [self] in
            guard openFile == nil, session.isRunning else { return }
            session.stopRunning()
        }
    }

    // MARK: - Previews

    /// **Every** change to a preview layer's connection to the camera must go through here.
    ///
    /// Stopping or starting the camera makes this queue wait for the main thread, while
    /// connecting or removing a preview makes the main thread wait for the camera. If both
    /// happen at once, the app freezes for good. So the change runs on the main thread while
    /// this queue is parked, and the two can never overlap.
    func changePreview(_ change: @escaping @MainActor @Sendable (AVCaptureSession) -> Void) {
        queue.async { [self] in
            // Safe, because the main thread never waits for this queue.
            DispatchQueue.main.sync {
                MainActor.assumeIsolated { change(session) }
            }
        }
    }

    private func currentVideoSize() -> CGSize? {
        let camera = session.inputs
            .compactMap { ($0 as? AVCaptureDeviceInput)?.device }
            .first { $0.hasMediaType(.video) }
        guard let camera else { return nil }
        let size = CMVideoFormatDescriptionGetDimensions(camera.activeFormat.formatDescription)
        return CGSize(width: Int(size.width), height: Int(size.height))
    }

    private func addInput(deviceID: String, kind: String) throws -> AVCaptureDevice {
        guard let device = AVCaptureDevice(uniqueID: deviceID) else {
            throw CaptureError.deviceUnavailable(kind)
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CaptureError.cannotUseDevice(device.localizedName) }
        session.addInput(input)
        return device
    }

    private func apply(_ choice: VideoFormatChoice, to camera: AVCaptureDevice) throws {
        guard camera.formats.indices.contains(choice.formatIndex) else { throw CaptureError.formatNotSupported }
        let format = camera.formats[choice.formatIndex]
        let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        let tolerance = 0.01
        guard Int(size.width) == choice.width, Int(size.height) == choice.height,
              let range = format.videoSupportedFrameRateRanges.first(where: {
                  choice.frameRate >= $0.minFrameRate - tolerance && choice.frameRate <= $0.maxFrameRate + tolerance
              })
        else { throw CaptureError.formatNotSupported }

        // At the limits, use the camera's own value. USB cameras report rates such as 30.00003.
        let duration = if abs(choice.frameRate - range.maxFrameRate) < tolerance {
            range.minFrameDuration
        } else if abs(choice.frameRate - range.minFrameRate) < tolerance {
            range.maxFrameDuration
        } else {
            CMTime(value: 1, timescale: CMTimeScale(choice.frameRate.rounded()))
        }
        camera.activeFormat = format
        camera.activeVideoMinFrameDuration = duration
        camera.activeVideoMaxFrameDuration = duration
    }

    // MARK: - Recording (H3, H4)

    func startRecording(to url: URL, losslessAudio: Bool) {
        queue.async { [self] in
            // Starting without a live video connection would crash the app, so check first.
            guard session.isRunning, openFile == nil,
                  let video = movieOutput.connection(with: .video), video.isActive
            else {
                continuation.yield(.finished(url, problem: "The camera is not ready.", fileWasSaved: false))
                return
            }
            guard !FileManager.default.fileExists(atPath: url.path) else {
                continuation.yield(.finished(url, problem: "That file already exists.", fileWasSaved: false))
                return
            }
            // E5: only the preview is mirrored. The saved video never is.
            if video.isVideoMirroringSupported {
                video.automaticallyAdjustsVideoMirroring = false
                video.isVideoMirrored = false
            }
            if let audio = movieOutput.connection(with: .audio) {
                movieOutput.setOutputSettings(losslessAudio ? Self.losslessSettings : nil, for: audio)
            }
            openFile = url
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    // Pause, resume and stop are sent whenever a file is open. `CaptureService` then checks
    // that macOS really did it.

    func pause() {
        queue.async { [self] in
            guard openFile != nil else { return }
            logFlags("Asking macOS to pause")
            movieOutput.pauseRecording()
        }
    }

    func resume() {
        queue.async { [self] in
            guard openFile != nil else { return }
            logFlags("Asking macOS to resume")
            movieOutput.resumeRecording()
        }
    }

    func stopRecording() {
        queue.async { [self] in
            guard openFile != nil else { return }
            logFlags("Asking macOS to stop")
            movieOutput.stopRecording()
        }
    }

    private func logFlags(_ message: String) {
        Log.capture.info("""
            \(message, privacy: .public). isRecording=\(self.movieOutput.isRecording) \
            isPaused=\(self.movieOutput.isRecordingPaused) \
            seconds=\(self.movieOutput.recordedDuration.seconds)
            """)
    }

    /// Recorded time (paused time is not counted), the paused flag, and the microphone level.
    /// Reading the level does not change the sound (F2, F5).
    func sample() async -> RecorderSample {
        await withCheckedContinuation { reply in
            queue.async { [self] in
                let seconds = movieOutput.recordedDuration.seconds
                let channels = movieOutput.connection(with: .audio)?.audioChannels ?? []
                reply.resume(returning: RecorderSample(
                    recordedSeconds: seconds.isFinite ? seconds : 0,
                    isPaused: movieOutput.isRecordingPaused,
                    averageLevel: channels.map(\.averagePowerLevel).max(),
                    peakLevel: channels.map(\.peakHoldLevel).max()
                ))
            }
        }
    }

    /// Uncompressed 24-bit audio.
    private static var losslessSettings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 24,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }

    private func perform<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Value, any Error>) in
            queue.async { reply.resume(with: Result { try work() }) }
        }
    }

    // MARK: - AVCaptureFileOutputRecordingDelegate

    func fileOutput(
        _ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]
    ) {
        continuation.yield(.started)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput, didPauseRecordingTo fileURL: URL, from connections: [AVCaptureConnection]
    ) {
        Log.capture.info("macOS sent the paused message")
        continuation.yield(.paused)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput, didResumeRecordingTo fileURL: URL, from connections: [AVCaptureConnection]
    ) {
        Log.capture.info("macOS sent the resumed message")
        continuation.yield(.resumed)
    }

    func fileOutput(
        _ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection], error: (any Error)?
    ) {
        // macOS can report an error and still have saved a good file.
        let saved = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool
        let problem = error?.localizedDescription
        let fileWasSaved = error == nil || saved == true
        // Mark the file closed first, so whoever reacts can set up the camera again.
        queue.async { [self] in
            if openFile == outputFileURL { openFile = nil }
            continuation.yield(.finished(outputFileURL, problem: problem, fileWasSaved: fileWasSaved))
        }
    }
}
