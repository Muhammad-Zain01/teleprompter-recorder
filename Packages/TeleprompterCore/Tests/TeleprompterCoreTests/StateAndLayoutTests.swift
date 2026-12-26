import AVFoundation
import Testing
@testable import TeleprompterCore

@Suite("Recording states")
struct RecordingPhaseTests {
    @Test("A normal take with a pause ends back at idle")
    func normalFlow() {
        var phase = RecordingPhase.idle
        let events: [RecordingPhase.Event] = [
            .startRequested, .started, .pauseRequested, .paused,
            .resumeRequested, .resumed, .stopRequested, .finished
        ]
        for event in events {
            let accepted = phase.apply(event)
            #expect(accepted, "\(event) was rejected in \(phase)")
        }
        #expect(phase == .idle)
    }

    @Test("Events that make no sense change nothing")
    func invalidEvents() {
        var phase = RecordingPhase.idle
        for event in [RecordingPhase.Event.pauseRequested, .stopRequested, .finished] {
            let accepted = phase.apply(event)
            #expect(!accepted)
        }
        #expect(phase == .idle)

        phase = .recording
        let startedTwice = phase.apply(.startRequested)
        #expect(!startedTwice)
        #expect(phase == .recording)
    }

    @Test("A lost device can end a recording from any state")
    func suddenFinish() {
        for start in [RecordingPhase.starting, .recording, .pausing, .paused, .resuming, .saving] {
            var phase = start
            let accepted = phase.apply(.finished)
            #expect(accepted)
            #expect(phase == .idle)
        }
    }

    @Test("Devices are locked while paused too (G2)")
    func deviceLock() {
        #expect(!RecordingPhase.idle.locksDevices)
        #expect(RecordingPhase.paused.locksDevices)
    }
}

@Suite("Notch placement")
struct NotchLayoutTests {
    // Measured on the target Mac: built-in screen to the right of an external screen.
    let builtIn = ScreenMetrics(
        frame: CGRect(x: 1920, y: 0, width: 1512, height: 982),
        visibleFrame: CGRect(x: 1920, y: 0, width: 1512, height: 950),
        safeAreaTop: 32, leftOfNotchWidth: 663, rightOfNotchWidth: 664
    )
    let external = ScreenMetrics(
        frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1055),
        safeAreaTop: 0, leftOfNotchWidth: nil, rightOfNotchWidth: nil
    )

    @Test("The notch is found")
    func notch() {
        #expect(builtIn.notch == CGRect(x: 2583, y: 950, width: 185, height: 32))
        #expect(external.notch == nil)
    }

    @Test("The panel touches the top, centred on the notch, with text below it")
    func notchScreenWins() throws {
        let placement = try #require(NotchPlacement.place(
            contentSize: CGSize(width: 520, height: 180), screens: [external, builtIn]
        ))
        #expect(placement.screenIndex == 1)
        #expect(placement.frame.maxY == builtIn.frame.maxY)
        #expect(placement.frame.midX == builtIn.notch?.midX)
        #expect(placement.frame.height == 212)
        #expect(placement.hiddenTopHeight == 32)
    }

    @Test("A narrow panel is still wider than the notch")
    func minimumWidth() throws {
        let placement = try #require(NotchPlacement.place(
            contentSize: CGSize(width: 100, height: 100), screens: [builtIn]
        ))
        #expect(placement.frame.width == CGFloat(185 + 48))
    }

    @Test("Without a notch it goes to the top centre, below the menu bar (C11)")
    func fallback() throws {
        let placement = try #require(NotchPlacement.place(
            contentSize: CGSize(width: 520, height: 180), screens: [external], preferredIndex: 5
        ))
        #expect(placement.frame.maxY == 1055)
        #expect(placement.frame.midX == 960)
        #expect(placement.hiddenTopHeight == 0)
        #expect(NotchPlacement.place(contentSize: .zero, screens: []) == nil)
    }
}

@Suite("Settings")
struct SettingsTests {
    @Test("Settings survive saving, and missing keys keep defaults")
    func saveAndLoad() throws {
        let suite = "TeleprompterTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var settings = AppSettings()
        settings.countdownSeconds = 10
        settings.lastCameraID = "camera"
        SettingsStore(defaults: defaults).save(settings)
        #expect(SettingsStore(defaults: defaults).load() == settings)

        let partial = try AppSettings.decode(Data(#"{"countdownSeconds": 7}"#.utf8))
        #expect(partial == AppSettings())
        let nested = try AppSettings.decode(Data(#"{"prompter": {"speed": 90}}"#.utf8))
        #expect(nested.prompter.speed == 90)
        #expect(nested.prompter.textSize == PrompterSettings().textSize)
        // Settings saved before the start delay existed get the default of 2 seconds.
        #expect(nested.prompter.startDelay == 2)
        #expect(partial.saveFolder == AppInfo.defaultSaveFolder)
    }
}

@Suite("Movie inspector")
struct MovieInspectorTests {
    @Test("Reads the size and length of a generated video")
    func generatedVideo() async throws {
        let temp = try TemporaryFolder()
        let url = temp.url.appending(path: "generated.mov")
        try await makeVideo(at: url, width: 320, height: 240, frames: 60, framesPerSecond: 30)

        let report = try await MovieInspector.inspect(url)

        #expect(report.isPlayable)
        #expect(report.width == 320)
        #expect(report.height == 240)
        #expect(abs(report.durationSeconds - 2) < 0.05)
        #expect(report.videoTrackCount == 1)
        #expect(report.audioTrackCount == 0)
        #expect(report.videoCodec == "avc1")
        #expect(report.trackLengthDifferenceMilliseconds == nil)
    }

}

func makeVideo(at url: URL, width: Int = 320, height: Int = 240, frames: Int = 30, framesPerSecond: Int32 = 30) async throws {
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
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        let pool = try #require(adaptor.pixelBufferPool)
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            let pixels = try #require(buffer)
            #expect(adaptor.append(pixels, withPresentationTime: CMTime(value: Int64(frame), timescale: framesPerSecond)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(frames), timescale: framesPerSecond))
        await writer.finishWriting()
    }
