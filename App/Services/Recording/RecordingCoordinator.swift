import AppKit
import Observation
import TeleprompterCore

/// The recording that was just saved, so you can play it or mark it as best.
struct SavedRecording: Equatable {
    let url: URL
    /// `nil` for a test recording.
    let takeID: Take.ID?
    let sectionID: TopicSection.ID?
    let title: String
    let report: RecordingReport?
    /// A retake took the place of the old video, which is in the Trash.
    var replacedOldVideo = false
}

/// The whole recording flow (H1–H12): countdown, take numbers, disk space, keeping the Mac
/// awake and settling the take afterwards.
@Observable
final class RecordingCoordinator {
    private(set) var countdownRemaining: Int?
    /// The section being recorded, or about to be.
    private(set) var activeSectionID: TopicSection.ID?
    /// The take being recorded again. It stays as it is until the new video is saved.
    private(set) var retakingTakeID: Take.ID?
    private(set) var lastSaved: SavedRecording?
    private(set) var testRecordings: [URL] = []
    private(set) var isPreparing = false
    private(set) var isFinishing = false
    var message: String?

    /// Called when the countdown starts, so the first line is ready to read.
    @ObservationIgnored var onPreparing: (() -> Void)?
    /// Called when a take starts, so scrolling text can begin (D5).
    @ObservationIgnored var onRecordingStarted: (() -> Void)?
    @ObservationIgnored var onRecordingEnded: (() -> Void)?

    private let capture: any CaptureServicing
    private let library: TopicLibrary
    private let settings: SettingsModel
    private let system: any SystemServicing

    @ObservationIgnored private var prepareTask: Task<Void, Never>?
    @ObservationIgnored private var diskTask: Task<Void, Never>?
    @ObservationIgnored private var awakeToken: (any NSObjectProtocol)?
    @ObservationIgnored private var goesToNextSection = false
    /// You pressed Retake while recording: drop this try and start over.
    @ObservationIgnored private var startsOver = false
    /// False if the recording ended on its own: sleep, a full disk, a lost device or quitting.
    @ObservationIgnored private var wasStoppedByYou = false
    /// The take you recorded last, which Retake records again.
    private var latestTakeID: Take.ID?
    @ObservationIgnored private var sleepTask: Task<Void, Never>?

    private struct Target {
        let url: URL
        let takeID: Take.ID?
        let sectionID: TopicSection.ID?
        /// The take this recording replaces, if it is a retake.
        let replacing: Take.ID?
        let title: String
        let details: Take.Details
        let requestedFormat: String
        let requestedLossless: Bool
    }

    init(
        capture: any CaptureServicing, library: TopicLibrary,
        settings: SettingsModel, system: any SystemServicing
    ) {
        self.capture = capture
        self.library = library
        self.settings = settings
        self.system = system

        // H10: stop and save before the Mac sleeps.
        sleepTask = Task { [weak self] in
            let sleeps = NSWorkspace.shared.notificationCenter
                .notifications(named: NSWorkspace.willSleepNotification).map { _ in () }
            for await _ in sleeps {
                guard let self, isBusy else { continue }
                message = "The recording was stopped because the Mac went to sleep."
                stopEarly()
            }
        }
    }

    /// True from the moment you press record until the take is saved.
    var isBusy: Bool {
        isPreparing || isFinishing || (capture.phase != .idle && capture.micTest == .idle)
    }

    /// G2: devices and settings that affect the file are locked.
    var locksDevices: Bool { isBusy || capture.micTest != .idle }

    var canStart: Bool {
        !isBusy && capture.micTest == .idle && capture.phase == .idle
            && (library.current == nil || library.selectedSection != nil)
    }

    var testFolder: URL {
        settings.value.saveFolder.appending(path: "_Test recordings", directoryHint: .isDirectory)
    }

    // MARK: - Controls

    func toggle() {
        isBusy ? stop() : start()
    }

    /// Records a new take.
    func start() {
        begin(retaking: nil)
    }

    /// The take that Retake records again: the last one you recorded in this section, or its newest.
    var currentTake: Take? {
        guard let section = library.selectedSection, let topic = library.topic else { return nil }
        let takes = topic.takes(for: section.id).filter { $0.status != .recording }
        return takes.first { $0.id == latestTakeID } ?? takes.last
    }

    /// While recording, a take can be started over once it is running or paused.
    var canRetake: Bool {
        guard library.current != nil else { return false }
        return isBusy ? !isPreparing && !isFinishing && capture.phase.canStop : canStart && currentTake != nil
    }

    /// H7: records a take again. The new video takes its place when it is saved, and the old one
    /// goes to the Trash. While recording, it drops what you have so far and starts over.
    func retake(_ take: Take? = nil) {
        guard canRetake else { return }
        if isBusy {
            startsOver = true
            wasStoppedByYou = true
            capture.stopRecording()
        } else if let take = take ?? currentTake {
            begin(retaking: take.id)
        }
    }

    private func begin(retaking takeID: Take.ID?) {
        guard canStart else { return }
        message = nil
        lastSaved = nil
        goesToNextSection = false
        startsOver = false
        wasStoppedByYou = false
        retakingTakeID = takeID
        activeSectionID = library.selectedSection?.id
        isPreparing = true
        onPreparing?()
        prepareTask = Task {
            await prepareAndRecord()
            isPreparing = false
            if capture.phase == .idle { cleanUp() }
        }
    }

    func togglePause() {
        capture.togglePause()
    }

    /// Stops and saves. During the countdown, it cancels instead.
    func stop(goToNextSection: Bool = false) {
        if !isPreparing {
            goesToNextSection = goToNextSection // H8
            wasStoppedByYou = true
        }
        stopEarly()
    }

    /// Stops and saves without your say. A retake then never replaces the earlier take.
    private func stopEarly() {
        if isPreparing {
            prepareTask?.cancel()
            countdownRemaining = nil
        } else {
            capture.stopRecording()
        }
    }

    /// Stops and waits until the take is saved. Used before quitting (H12).
    /// It gives up after a while, so the app can always be closed. The take is then
    /// recovered the next time the topic opens (H11).
    func stopAndWait() async {
        let deadline = ContinuousClock.now + .seconds(20)
        // A recording that is still starting must start before it can stop.
        while isBusy, ContinuousClock.now < deadline {
            startsOver = false
            if isPreparing || capture.phase.canStop || capture.phase == .saving { stopEarly() }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// J6: not allowed while recording.
    func selectSection(by step: Int) {
        guard !isBusy, let topic = library.topic, let id = library.selectedSectionID,
              let next = topic.section(after: id, by: step)
        else { return }
        library.selectedSectionID = next.id
    }

    func dismissSaved() {
        lastSaved = nil
    }

    // MARK: - Starting

    private func prepareAndRecord() async {
        await capture.startPreview(for: .recorder)
        guard capture.isPreviewReady else {
            message = capture.cameraAccess == .granted && capture.microphoneAccess == .granted
                ? "The camera or microphone is not ready. Check the Record screen."
                : "Allow the camera and microphone on the Record screen first."
            return
        }

        let folder = library.current?.takesFolder ?? testFolder
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            message = "The recording could not start. \(error.localizedDescription)"
            return
        }
        guard hasSpaceToStart(at: folder) else { return }

        // H2
        for remaining in stride(from: settings.value.countdownSeconds, to: 0, by: -1) {
            countdownRemaining = remaining
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { break }
        }
        countdownRemaining = nil
        guard !Task.isCancelled else { return }
        guard capture.isPreviewReady, capture.phase == .idle else {
            message = "A device changed during the countdown, so nothing was recorded."
            return
        }

        do {
            let target = try makeTarget()
            let started = capture.record(to: target.url) { [weak self] outcome in
                guard let self else { return }
                isFinishing = true
                Task { await self.finish(outcome, target: target) }
            }
            guard started else {
                if let takeID = target.takeID { library.settleTake(takeID, result: .nothingRecorded) }
                message = "The camera is not ready."
                return
            }
            keepAwake()
            watchDiskSpace(at: folder)
            onRecordingStarted?()
        } catch {
            message = "The recording could not start. \(error.localizedDescription)"
        }
    }

    private func makeTarget() throws -> Target {
        let details = Take.Details(
            camera: capture.cameras.first { $0.id == capture.selectedCameraID }?.name,
            microphone: capture.microphones.first { $0.id == capture.selectedMicrophoneID }?.name
        )
        let format = capture.selectedFormat?.label ?? "Chosen by macOS"
        let lossless = settings.value.useLosslessAudio

        if library.current != nil {
            guard let section = library.selectedSection else { throw LibraryError.noTopic }
            // Always a new file, also for a retake, so a failed recording never costs you a take.
            let reserved = try library.reserveTake(sectionID: section.id, details: details)
            return Target(
                url: reserved.url, takeID: reserved.take.id, sectionID: section.id,
                replacing: retakingTakeID,
                title: "\(section.title), take \(reserved.take.number)", details: details,
                requestedFormat: format, requestedLossless: lossless
            )
        }

        let stamp = Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))-\(minute: .twoDigits)-\(second: .twoDigits)",
            timeZone: .current, calendar: Calendar(identifier: .gregorian)
        ))
        let existing = try FileManager.default.contentsOfDirectory(atPath: testFolder.path)
        let name = FileNaming.unused("test_\(stamp).mov", separator: "-", among: existing)
        return Target(
            url: testFolder.appending(path: name), takeID: nil, sectionID: nil, replacing: nil,
            title: "Test recording", details: details,
            requestedFormat: format, requestedLossless: lossless
        )
    }

    // MARK: - While recording

    private func hasSpaceToStart(at folder: URL) -> Bool {
        guard let free = system.freeSpaceBytes(at: folder) else { return true }
        switch DiskSpacePolicy.level(freeBytes: free) {
        case .fine:
            return true
        case .low:
            message = "Free space is getting low: \(Self.format(free)) left."
            return true
        case .tooLowToStart, .mustStop:
            message = "Only \(Self.format(free)) is free. Free at least 2 GB before recording."
            return false
        }
    }

    private func watchDiskSpace(at folder: URL) {
        diskTask?.cancel()
        diskTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self, !Task.isCancelled else { return }
                if let free = system.freeSpaceBytes(at: folder),
                   DiskSpacePolicy.level(freeBytes: free) == .mustStop {
                    message = "The disk is almost full, so the recording was stopped and saved."
                    stopEarly()
                    return
                }
            }
        }
    }

    private static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func keepAwake() {
        awakeToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
            reason: "Recording video"
        )
    }

    private func cleanUp() {
        diskTask?.cancel()
        if let awakeToken { ProcessInfo.processInfo.endActivity(awakeToken) }
        awakeToken = nil
        activeSectionID = nil
        retakingTakeID = nil
        countdownRemaining = nil
        capture.stopPreview(for: .recorder)
    }

    // MARK: - Finishing

    private func finish(_ outcome: RecordingOutcome, target: Target) async {
        onRecordingEnded?()
        if let problem = outcome.problem {
            let text = outcome.neverStarted
                ? "The recording could not start: \(problem)"
                : "Recording ended early: \(problem) "
                    + (outcome.fileWasSaved ? "The video was saved." : "The video may be incomplete.")
            message = [message, text].compactMap { $0 }.joined(separator: " ")
        }

        let result = await TakeCompletion.result(
            file: target.url, endedNormally: outcome.problem == nil, details: target.details
        )
        if let takeID = target.takeID { library.settleTake(takeID, result: result) }
        let saved = settleRetake(target, result: result)
        latestTakeID = saved.takeID ?? latestTakeID

        if FileManager.default.fileExists(atPath: saved.url.path) {
            let movie = try? await MovieInspector.inspect(saved.url)
            let report = movie.map {
                RecordingReport(
                    url: saved.url, movie: $0,
                    requestedFormat: target.requestedFormat,
                    requestedLosslessAudio: target.requestedLossless,
                    pauseCount: outcome.pauseCount
                )
            }
            lastSaved = SavedRecording(
                url: saved.url, takeID: saved.takeID, sectionID: target.sectionID,
                title: saved.title, report: report, replacedOldVideo: saved.replacedOldVideo
            )
        }
        loadTestRecordings()

        let moveOn = goesToNextSection
        let again = startsOver
        cleanUp()
        isFinishing = false
        if again {
            // The first try of a new take stays listed until the next one is saved.
            begin(retaking: saved.takeID)
        } else if moveOn {
            selectSection(by: 1)
        }
    }

    private struct Settled {
        var url: URL
        var takeID: Take.ID?
        var title: String
        var replacedOldVideo = false
    }

    /// H7: puts a good retake in the old take's place. In every other case the old take stays.
    private func settleRetake(_ target: Target, result: TakeCompletion.Result) -> Settled {
        var settled = Settled(url: target.url, takeID: target.takeID, title: target.title)
        if case .nothingRecorded = result { settled.takeID = nil }
        guard let newID = target.takeID, let stored = library.current,
              let old = stored.topic.takes.first(where: { $0.id == target.replacing })
        else { return settled }

        let kept = Settled(url: stored.url(for: old), takeID: old.id, title: target.title)
        if startsOver {
            library.discardTry(newID)
            return kept
        }
        if case .keep(.complete, _) = result, wasStoppedByYou, library.finishRetake(newID, replacing: old.id) {
            let section = library.topic?.section(old.sectionID)?.title ?? old.titleAtRecording
            settled = kept
            settled.title = "\(section), \(old.name ?? "take \(old.number)")"
            settled.replacedOldVideo = true
            return settled
        }
        message = [message, "The earlier take was kept."].compactMap { $0 }.joined(separator: " ")
        return settled
    }

    // MARK: - Test recordings (when no topic is open)

    func loadTestRecordings() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: testFolder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        testRecordings = urls
            .filter { $0.pathExtension.lowercased() == "mov" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
}
