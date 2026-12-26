import AVFoundation
import Observation
import TeleprompterCore

/// Keeps the camera and recorder state for the screens and tells `CaptureEngine` what to do.
/// It knows nothing about topics. `RecordingCoordinator` handles those.
@Observable
final class CaptureService: CaptureServicing {
    private(set) var cameraAccess = PermissionService.access(for: .video)
    private(set) var microphoneAccess = PermissionService.access(for: .audio)
    private(set) var cameras: [CaptureDeviceInfo] = []
    private(set) var microphones: [CaptureDeviceInfo] = []
    private(set) var selectedCameraID: String?
    private(set) var selectedMicrophoneID: String?
    private(set) var formats: [VideoFormatChoice] = []
    private(set) var selectedFormat: VideoFormatChoice?
    private(set) var phase = RecordingPhase.idle
    private(set) var recordedSeconds = 0.0
    private(set) var videoSize = CGSize(width: 1920, height: 1080)
    private(set) var configurationVersion = 0
    private(set) var isPreviewReady = false
    private(set) var micLevel: MicLevel?
    private(set) var micWarning: MicLevelMonitor.Warning?
    private(set) var micTest = MicTestState.idle
    private(set) var cameraEffects: [String] = []
    private(set) var microphoneMode: String?
    var notice: String?

    var previewSource: CameraPreviewSource? {
        CameraPreviewSource { [engine] in engine.changePreview($0) }
    }

    private static let micTestSeconds = 5.0
    private static let startTimeout = 8.0

    private let engine = CaptureEngine()
    private let settings: SettingsModel
    @ObservationIgnored private var previewUsers: Set<PreviewUser> = []
    @ObservationIgnored private var pauseCount = 0
    @ObservationIgnored private var onFinish: ((RecordingOutcome) -> Void)?
    @ObservationIgnored private var confirmer: TransitionConfirmer?
    @ObservationIgnored private var requestedAt = ContinuousClock.now
    @ObservationIgnored private var levelMonitor = MicLevelMonitor()
    @ObservationIgnored private var monitorTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundTasks: [Task<Void, Never>] = []
    @ObservationIgnored private var micTestPlayer: AVPlayer?

    init(settings: SettingsModel) {
        self.settings = settings

        let events = engine.events
        backgroundTasks.append(Task { [weak self] in
            for await event in events { await self?.handle(event) }
        })
        // G3: keep the lists up to date as devices come and go.
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            backgroundTasks.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in () }) {
                    await self?.devicesChanged()
                }
            })
        }
    }

    // MARK: - Permission and preview

    func refreshAccess() {
        cameraAccess = PermissionService.access(for: .video)
        microphoneAccess = PermissionService.access(for: .audio)
    }

    func requestAccess() async {
        await PermissionService.request(.video)
        await PermissionService.request(.audio)
        refreshAccess()
        if !previewUsers.isEmpty { await setUp() }
    }

    func startPreview(for user: PreviewUser) async {
        previewUsers.insert(user)
        refreshAccess()
        if !isPreviewReady { await setUp() }
    }

    func stopPreview(for user: PreviewUser) {
        previewUsers.remove(user)
        turnOffIfUnused()
    }

    private func setUp() async {
        guard cameraAccess == .granted, microphoneAccess == .granted, phase == .idle else { return }
        reloadDeviceLists()
        chooseRememberedDevices()
        await configure()
    }

    private func turnOffIfUnused() {
        // The camera stays on while recording, even if you open another screen.
        guard previewUsers.isEmpty, phase == .idle else { return }
        engine.stop()
        monitorTask?.cancel()
        monitorTask = nil
        isPreviewReady = false
        micLevel = nil
        micWarning = nil
    }

    // MARK: - Choosing devices (G1, G2, G5)

    func selectCamera(_ id: String) async {
        guard !phase.locksDevices else { return }
        selectedCameraID = id
        notice = nil
        settings.value.lastCameraID = id
        loadFormats()
        await configure()
    }

    func selectMicrophone(_ id: String) async {
        guard !phase.locksDevices else { return }
        selectedMicrophoneID = id
        notice = nil
        settings.value.lastMicrophoneID = id
        levelMonitor = MicLevelMonitor()
        await configure()
    }

    func selectFormat(_ choice: VideoFormatChoice?) async {
        guard !phase.locksDevices, let cameraID = selectedCameraID else { return }
        selectedFormat = choice
        settings.value.formatByCamera[cameraID] = choice?.id ?? VideoFormatChoice.automaticID
        await configure()
    }

    private func reloadDeviceLists() {
        cameras = CaptureDevices.cameras()
        microphones = CaptureDevices.microphones()
    }

    /// Uses your last choice. If it is missing, the app asks instead of picking another.
    private func chooseRememberedDevices() {
        var missing: [String] = []

        if selectedCameraID == nil {
            if let last = settings.value.lastCameraID {
                if cameras.contains(where: { $0.id == last }) { selectedCameraID = last }
                else { missing.append("camera") }
            } else {
                // First run only. The picker shows what was chosen.
                selectedCameraID = (cameras.first(where: \.isBuiltIn) ?? cameras.first)?.id
                settings.value.lastCameraID = selectedCameraID
            }
            loadFormats()
        }
        if selectedMicrophoneID == nil {
            if let last = settings.value.lastMicrophoneID {
                if microphones.contains(where: { $0.id == last }) { selectedMicrophoneID = last }
                else { missing.append("microphone") }
            } else {
                selectedMicrophoneID = (microphones.first(where: \.isBuiltIn) ?? microphones.first)?.id
                settings.value.lastMicrophoneID = selectedMicrophoneID
            }
        }
        if !missing.isEmpty {
            notice = "Your last \(missing.joined(separator: " and ")) is not connected. Choose another."
        }
    }

    private func loadFormats() {
        formats = selectedCameraID.map { CaptureDevices.formats(forCameraID: $0) } ?? []
        let saved = selectedCameraID.flatMap { settings.value.formatByCamera[$0] }
        selectedFormat = formats.first { $0.id == saved ?? VideoFormatChoice.preferredID }
    }

    private func configure() async {
        isPreviewReady = false
        do {
            let size = try await engine.run(
                cameraID: selectedCameraID, microphoneID: selectedMicrophoneID, format: selectedFormat
            )
            if let size { videoSize = size }
            isPreviewReady = selectedCameraID != nil && selectedMicrophoneID != nil
            startMonitoring()
            turnOffIfUnused()
        } catch {
            Log.capture.error("Setup failed: \(error.localizedDescription, privacy: .public)")
            notice = error.localizedDescription
        }
        configurationVersion += 1
    }

    private func devicesChanged() async {
        let oldNames = Dictionary(
            (cameras + microphones).map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first }
        )
        reloadDeviceLists()
        guard cameraAccess == .granted else { return }

        var lost: [String] = []
        if let id = selectedCameraID, !cameras.contains(where: { $0.id == id }) {
            lost.append(oldNames[id] ?? "The camera")
            selectedCameraID = nil
            formats = []
            selectedFormat = nil
        }
        if let id = selectedMicrophoneID, !microphones.contains(where: { $0.id == id }) {
            lost.append(oldNames[id] ?? "The microphone")
            selectedMicrophoneID = nil
        }

        if !lost.isEmpty {
            let message = "\(lost.joined(separator: " and ")) was disconnected."
            if phase == .idle {
                notice = "\(message) Choose another."
                if !previewUsers.isEmpty { await configure() }
            } else {
                // G4: stop and keep what can be saved.
                notice = "\(message) The recording was stopped."
                isPreviewReady = false
                phase.apply(.stopRequested)
                engine.stopRecording()
            }
            return
        }

        // Your own last choice is back. Select it again, and say so (G5).
        let cameraReturned = selectedCameraID == nil
            && cameras.contains { $0.id == settings.value.lastCameraID }
        let microphoneReturned = selectedMicrophoneID == nil
            && microphones.contains { $0.id == settings.value.lastMicrophoneID }
        if phase == .idle, !previewUsers.isEmpty, cameraReturned || microphoneReturned {
            chooseRememberedDevices()
            notice = "Your device is connected again and selected."
            await configure()
        }
    }

    // MARK: - Recording (H3, H4)

    func record(to url: URL, onFinish: @escaping (RecordingOutcome) -> Void) -> Bool {
        guard phase.canStart, isPreviewReady else { return false }
        self.onFinish = onFinish
        pauseCount = 0
        recordedSeconds = 0
        confirmer = nil
        phase.apply(.startRequested)
        requestedAt = .now
        engine.startRecording(to: url, losslessAudio: settings.value.useLosslessAudio)
        return true
    }

    func togglePause() {
        if phase.canPause {
            phase.apply(.pauseRequested)
            beginTransition(wantsPause: true)
            engine.pause()
        } else if phase.canResume {
            phase.apply(.resumeRequested)
            beginTransition(wantsPause: false)
            engine.resume()
        }
    }

    func stopRecording() {
        guard phase.canStop else {
            // Pressing stop again while saving asks macOS again, so it can't get stuck.
            if phase == .saving { engine.stopRecording() }
            return
        }
        confirmer = nil
        phase.apply(.stopRequested)
        engine.stopRecording()
    }

    private func beginTransition(wantsPause: Bool) {
        confirmer = TransitionConfirmer(wantsPause: wantsPause, recordedSeconds: recordedSeconds)
        requestedAt = .now
    }

    private func confirmPause(_ isPaused: Bool, proof: String) {
        let applied = phase.apply(isPaused ? .paused : .resumed)
        guard applied else { return }
        confirmer = nil
        if isPaused { pauseCount += 1 }
        Log.capture.info("\(isPaused ? "Pause" : "Resume", privacy: .public) confirmed by \(proof, privacy: .public)")
    }

    /// The same safety for starting: if the file is growing, it has started.
    private func checkStart(_ sample: RecorderSample) {
        guard phase == .starting else { return }
        if sample.recordedSeconds > 0.3 {
            phase.apply(.started)
            Log.capture.info("Start confirmed by the recorded length")
        } else if ContinuousClock.now - requestedAt > .seconds(Self.startTimeout) {
            Log.capture.error("macOS did not start recording")
            notice = "macOS did not start the recording. Try again."
            engine.stopRecording()
            requestedAt = .now
        }
    }

    /// Checks the recorder itself, in case macOS never sends its message.
    private func checkTransition(_ sample: RecorderSample) {
        guard var current = confirmer else { return }
        let elapsed = (ContinuousClock.now - requestedAt) / .seconds(1)
        switch current.check(pausedFlag: sample.isPaused, recordedSeconds: sample.recordedSeconds, elapsed: elapsed) {
        case .waiting:
            confirmer = current
        case let .confirmed(proof):
            confirmPause(current.wantsPause, proof: proof.rawValue)
        case .timedOut:
            confirmer = nil
            phase.apply(current.wantsPause ? .pauseFailed : .resumeFailed)
            let action = current.wantsPause ? "pause" : "resume"
            notice = "macOS did not \(action) the recording. Press the red stop button to save this take."
            Log.capture.error("macOS did not \(action, privacy: .public)")
        }
    }

    private func handle(_ event: CaptureEvent) async {
        switch event {
        case .started:
            phase.apply(.started)
        case .paused:
            confirmPause(true, proof: "the macOS message")
        case .resumed:
            confirmPause(false, proof: "the macOS message")
        case let .finished(url, problem, fileWasSaved):
            await finish(url: url, problem: problem, fileWasSaved: fileWasSaved)
        case let .sessionProblem(message):
            Log.capture.error("Session problem: \(message, privacy: .public)")
            notice = message
            stopRecording()
        }
    }

    private func finish(url: URL, problem: String?, fileWasSaved: Bool) async {
        let outcome = RecordingOutcome(
            url: url, problem: problem, fileWasSaved: fileWasSaved,
            neverStarted: phase == .starting && !fileWasSaved, pauseCount: pauseCount
        )
        confirmer = nil
        phase.apply(.finished)
        let handler = onFinish
        onFinish = nil
        handler?(outcome)

        if previewUsers.isEmpty {
            turnOffIfUnused()
        } else if !isPreviewReady {
            await configure()
        }
    }

    // MARK: - Watching levels and time

    private func startMonitoring() {
        guard monitorTask == nil else { return }
        levelMonitor = MicLevelMonitor()
        monitorTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                guard let self else { return }
                let sample = await engine.sample()
                if Task.isCancelled { return }
                use(sample)
                // Effects change rarely, so check them every two seconds.
                if tick.isMultiple(of: 20) { checkEffects() }
                tick += 1
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func use(_ sample: RecorderSample) {
        if phase != .idle, phase != .starting { recordedSeconds = sample.recordedSeconds }
        checkStart(sample)
        checkTransition(sample)
        if let average = sample.averageLevel, let peak = sample.peakLevel {
            micLevel = MicLevel(averageDecibels: average, peakDecibels: peak)
            let time = Date.now.timeIntervalSinceReferenceDate
            let warning = levelMonitor.add(peak: peak, at: time)
            if warning != micWarning { micWarning = warning }
        }
    }

    private func checkEffects() {
        let effects = selectedCameraID.map { CaptureEffects.activeCameraEffects(cameraID: $0) } ?? []
        if effects != cameraEffects { cameraEffects = effects }
        let mode = CaptureEffects.specialMicrophoneMode()
        if mode != microphoneMode { microphoneMode = mode }
    }

    // MARK: - Microphone test (F4)

    /// Records five seconds into a temporary file, plays it back, then removes that temporary file.
    func runMicTest() {
        guard micTest == .idle, phase == .idle, isPreviewReady else { return }
        let url = URL.temporaryDirectory.appending(path: "mic-test-\(UUID().uuidString).mov")
        let started = record(to: url) { [weak self] outcome in
            Task { await self?.playMicTest(outcome) }
        }
        guard started else { return }
        micTest = .recording(secondsLeft: Int(Self.micTestSeconds))

        Task { [weak self] in
            let deadline = ContinuousClock.now + .seconds(Self.micTestSeconds + 3)
            while let self, phase != .idle {
                if recordedSeconds >= Self.micTestSeconds || ContinuousClock.now > deadline {
                    stopRecording()
                    return
                }
                let left = max(Int((Self.micTestSeconds - recordedSeconds).rounded(.up)), 0)
                micTest = .recording(secondsLeft: left)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    private func playMicTest(_ outcome: RecordingOutcome) async {
        defer {
            micTestPlayer = nil
            micTest = .idle
            try? FileManager.default.removeItem(at: outcome.url)
        }
        guard outcome.fileWasSaved else {
            notice = "The microphone test failed. \(outcome.problem ?? "")"
            return
        }
        micTest = .playing
        let player = AVPlayer(url: outcome.url)
        micTestPlayer = player
        player.play()
        try? await Task.sleep(for: .seconds(Self.micTestSeconds + 0.5))
    }
}
