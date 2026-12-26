#if DEBUG
import AppKit
import Synchronization

/// Debug builds only. Uses the **real** camera to open and leave the Record screen and the
/// floating preview many times, quickly and slowly. It never records or saves anything.
/// A watchdog on another thread reports if the screen stops answering.
///
///     open -n -W TeleprompterRecorder.app --args -CameraStressTest /path/to/log.txt
enum CameraStressTest {
    private static let rounds = 40
    /// Seconds to stay, from "before the camera is ready" to "long enough to see it".
    private static let stays = [0.02, 0.6, 0.1, 1.2, 0.0, 0.35, 0.05, 2.0, 0.2]

    static func runIfRequested(_ app: AppState) async -> Bool {
        guard let path = UserDefaults.standard.string(forKey: "CameraStressTest") else { return false }
        let log = Log(path: path)
        guard app.capture.cameraAccess == .granted, app.capture.microphoneAccess == .granted else {
            await app.capture.requestAccess()
            log.write("Camera or microphone access was needed. Allow it and run the test again.")
            NSApp.terminate(nil)
            return true
        }
        let watchdog = Watchdog(log: log)
        watchdog.start()

        var shown = 0
        var checked = 0
        var bad = 0
        for round in 0..<rounds {
            let stay = stays[round % stays.count]
            let leave = stays[(round + 4) % stays.count]
            // Some rounds also use the floating preview at the same time.
            let floats = round % 5 == 3
            watchdog.step = "round \(round + 1): open Record"
            app.screen = .record
            if floats { app.cameraPanel.show() }
            // Most rounds wait for the live picture, like when you look at it.
            if round % 4 != 2 {
                let deadline = ContinuousClock.now + .seconds(8)
                while !app.capture.isPreviewReady, ContinuousClock.now < deadline {
                    try? await Task.sleep(for: .milliseconds(20))
                }
                if app.capture.isPreviewReady { shown += 1 }
            }
            try? await Task.sleep(for: .seconds(stay))
            // After a longer stay, every preview on screen must be running and mirrored right.
            // It may still be connecting, so give it a few seconds, and note how long it took.
            if stay >= 1, app.capture.isPreviewReady {
                let mirrored = app.settings.value.mirrorsPreview
                let began = ContinuousClock.now
                var states: [(Bool, Bool)] = []
                var isGood = false
                while !isGood, ContinuousClock.now - began < .seconds(5) {
                    states = NSApp.windows.filter(\.isVisible).compactMap(\.contentView).flatMap(previews)
                        .map { $0.testState }
                    isGood = !states.isEmpty && states.allSatisfy { $0 == (true, mirrored) }
                    if !isGood { try? await Task.sleep(for: .milliseconds(50)) }
                }
                checked += 1
                if !isGood { bad += 1 }
                let took = (ContinuousClock.now - began) / .seconds(1)
                if !isGood || took > 0.04 {
                    log.write("check in round \(round + 1): \(isGood ? "live" : "NOT live") after "
                        + "\(String(format: "%.2f", took)) s, previews \(states)")
                }
            }
            watchdog.step = "round \(round + 1): leave Record"
            if floats { app.cameraPanel.hide() }
            app.screen = .editor
            try? await Task.sleep(for: .seconds(leave))
            log.write("round \(round + 1) ok")
        }
        let verdict = bad == 0 && checked > 0 ? "PASSED" : "FAILED"
        log.write("\(verdict): \(rounds) rounds, no freeze, camera ready in \(shown), "
            + "live and mirrored preview in \(checked - bad) of \(checked) checks")
        NSApp.terminate(nil)
        return true
    }

    private static func previews(in view: NSView) -> [PreviewNSView] {
        if let preview = view as? PreviewNSView { return [preview] }
        return view.subviews.flatMap(previews)
    }

    nonisolated private final class Log: Sendable {
        private let path: String

        init(path: String) {
            self.path = path
            FileManager.default.createFile(atPath: path, contents: nil)
        }

        func write(_ line: String) {
            guard let file = FileHandle(forWritingAtPath: path) else { return }
            defer { try? file.close() }
            _ = try? file.seekToEnd()
            try? file.write(contentsOf: Data((line + "\n").utf8))
        }
    }

    nonisolated private final class Watchdog: Sendable {
        private static let limit = Duration.seconds(10)

        private let log: Log
        private let state = Mutex((lastAnswer: ContinuousClock.now, step: "starting"))

        init(log: Log) { self.log = log }

        var step: String {
            get { state.withLock { $0.step } }
            set { state.withLock { $0.step = newValue } }
        }

        func start() {
            Thread.detachNewThread { [self] in
                while true {
                    DispatchQueue.main.async { self.state.withLock { $0.lastAnswer = .now } }
                    Thread.sleep(forTimeInterval: 0.5)
                    let (last, step) = state.withLock { ($0.lastAnswer, $0.step) }
                    if ContinuousClock.now - last > Self.limit {
                        log.write("FROZE: the screen stopped answering at \(step)")
                        // The main thread is stuck, so a normal quit can't work.
                        _exit(2)
                    }
                }
            }
        }
    }
}
#endif
