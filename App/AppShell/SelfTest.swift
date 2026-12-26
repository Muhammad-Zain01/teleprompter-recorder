#if DEBUG
import AppKit
import SwiftUI
import TeleprompterCore

/// Debug builds only. Runs the whole app flow with a **simulated** camera, in a folder you give it:
///
///     TeleprompterRecorder -SelfTest /path/to/empty/folder
///
/// Add `-SelfTestPart recording`, `windows` or `pictures` to run one part. The parts share nothing,
/// so they can run at the same time, each with its own folder.
///
/// It uses its own settings and save folder, so your topics are never touched. Everything else is
/// real: saving, takes, export, the floating windows and shortcut registration.
enum SelfTest {
    /// The parts of the test. Only `windows` registers shortcuts.
    enum Part: String {
        case recording, windows, pictures
    }

    /// `nil` runs all parts, one after the other.
    private static var part: Part? {
        UserDefaults.standard.string(forKey: "SelfTestPart").flatMap(Part.init)
    }

    private static var suiteName: String {
        ["com.teleprompterrecorder.selftest", part?.rawValue].compactMap(\.self).joined(separator: ".")
    }

    private static var folder: URL? {
        UserDefaults.standard.string(forKey: "SelfTest").map { URL(filePath: $0, directoryHint: .isDirectory) }
    }

    /// The app state for a self-test, or `nil` for a normal launch.
    static func appState() -> AppState? {
        guard let folder, let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        defaults.removePersistentDomain(forName: suiteName)
        return makeState(folder: folder, defaults: defaults)
    }

    private static func makeState(folder: URL, defaults: UserDefaults) -> AppState {
        let settings = SettingsModel(store: SettingsStore(defaults: defaults))
        settings.value.saveFolderPath = folder.appending(path: "Videos").path
        settings.value.countdownSeconds = 0
        return AppState(
            settings: settings, capture: SimulatedCaptureService(),
            hotkeys: part == nil || part == .windows ? CarbonHotkeyService() : PreviewHotkeyService(),
            system: SelfTestSystemService(trash: folder.appending(path: "Trash"))
        )
    }

    static func runIfRequested(_ app: AppState) async -> Bool {
        guard let folder else { return false }
        var runner = Runner(app: app, folder: folder)
        await runner.run()
        NSApp.terminate(nil)
        return true
    }

    private struct Runner {
        let app: AppState
        let folder: URL
        private var lines: [String] = []
        private var failures = 0
        /// A take that is long enough to show in the trim picture.
        private var trimSource: Take?

        init(app: AppState, folder: URL) {
            self.app = app
            self.folder = folder
        }

        private var library: TopicLibrary { app.library }
        private var recorder: RecordingCoordinator { app.recorder }
        private var topic: Topic { library.topic ?? Topic(name: "none") }

        mutating func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            if !passed { failures += 1 }
            lines.append("\(passed ? "PASS" : "FAIL")  \(name)\(detail.isEmpty ? "" : "  [\(detail)]")")
            log()
        }

        private func log() {
            try? lines.joined(separator: "\n").write(
                to: folder.appending(path: "selftest.log"), atomically: true, encoding: .utf8
            )
        }

        private func wait(_ seconds: Double) async {
            try? await Task.sleep(for: .seconds(seconds))
        }

        @discardableResult
        private func waitFor(_ condition: () -> Bool, timeout: Double = 8) async -> Bool {
            let deadline = ContinuousClock.now + .seconds(timeout)
            while !condition() {
                if ContinuousClock.now > deadline { return false }
                await wait(0.03)
            }
            return true
        }

        private func takeFile(_ take: Take) -> URL? { library.current?.url(for: take) }

        private func exists(_ url: URL?) -> Bool {
            url.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }

        private mutating func recordTake(pauses: Int = 0, goToNext: Bool = false) async -> Bool {
            recorder.start()
            guard await waitFor({ app.capture.phase == .recording }) else { return false }
            await wait(0.4)
            for _ in 0..<pauses {
                recorder.togglePause()
                guard await waitFor({ app.capture.phase == .paused }) else { return false }
                await wait(0.1)
                recorder.togglePause()
                guard await waitFor({ app.capture.phase == .recording }) else { return false }
                await wait(0.1)
            }
            recorder.stop(goToNextSection: goToNext)
            return await waitFor { !recorder.isBusy }
        }

        mutating func run() async {
            await app.start()
            let part = SelfTest.part
            if part == nil || part == .recording {
                await topicsAndRecording()
                await retakes()
                await takesAndExport()
                await renameAndTrim()
                await recoveryAndReopen()
            }
            if part == .windows || part == .pictures { await sampleTopic() }
            if part == nil || part == .windows { await windowsAndShortcuts() }
            if part == nil || part == .pictures { await pictures() }
            lines.append(failures == 0 ? "RESULT: all checks passed" : "RESULT: \(failures) check(s) failed")
            log()
        }

        private static let outline = """
            ## Hook
            - Most RAG demos fail on real data
            - Here is why
            - And how to fix it
            - Three steps
            - Let's start
            ## Problem
            - Chunks lose their context
            - Search returns the wrong page
            ## Example
            - A support bot that guesses
            """

        /// Adds a finished take with a real video file, without recording.
        private func addTake(to sectionID: UUID, seconds: Double) async -> Take? {
            guard let reserved = try? library.reserveTake(sectionID: sectionID, details: .init()),
                  (try? await SyntheticMovie.write(to: reserved.url, seconds: seconds)) != nil
            else { return nil }
            library.settleTake(reserved.take.id, result: await TakeCompletion.result(
                file: reserved.url, endedNormally: true, details: .init()
            ))
            return topic.takes.first { $0.id == reserved.take.id && $0.isUsable }
        }

        /// What the recording part leaves behind, for a run that skips it.
        private mutating func sampleTopic() async {
            guard await library.create(named: "RAG Part 1") else { return check("Sample topic", false) }
            library.addSections(from: Outline.parse(Self.outline))
            let hook = topic.activeSections[0].id
            library.edit { $0.updateSection(hook) { $0.title = "Opening" } }
            for section in topic.activeSections {
                for seconds in [4.0, 2.0] {
                    guard let take = await addTake(to: section.id, seconds: seconds) else {
                        return check("Sample topic", false)
                    }
                    if seconds == 4 {
                        library.setBestTake(take.id, for: section.id)
                        if section.id == hook { trimSource = take }
                    }
                }
            }
        }

        private mutating func topicsAndRecording() async {
            let created = await library.create(named: "RAG Part 1")
            check("A1/A2 create a topic with its own folder", created && exists(library.current?.takesFolder))
            library.addSections(from: Outline.parse(Self.outline))
            check("B3 pasted outline made 3 sections", topic.activeSections.map(\.title) == ["Hook", "Problem", "Example"])
            check("B4 auto-save writes outline.md", library.saveNow()
                && (library.current.flatMap { try? String(contentsOf: $0.outlineFile, encoding: .utf8) })?.contains("## Problem") == true)

            var recorded = true
            for section in topic.activeSections {
                library.selectedSectionID = section.id
                for _ in 0..<2 where recorded { recorded = await recordTake() }
            }
            let takes = topic.takes
            check("Final test 1: 3 sections, 2 takes each", recorded && takes.count == 6
                && takes.allSatisfy { $0.status == .complete && exists(takeFile($0)) }, "\(takes.count) takes")
            check("Take file names", takes.first?.fileName == "01-hook_take-01.mov"
                && takes.last?.fileName == "03-example_take-02.mov")

            library.selectedSectionID = topic.activeSections[0].id
            app.settings.value.countdownSeconds = 2
            recorder.start()
            let sawCountdown = await waitFor { recorder.countdownRemaining != nil }
            check("H2 countdown shows", sawCountdown)
            recorder.stop()
            await waitFor { !recorder.isBusy }
            check("Cancelling the countdown records nothing", topic.takes.count == 6)
            app.settings.value.countdownSeconds = 0

            let paused = await recordTake(pauses: 5)
            check("Final test 4 (states): pause and resume 5 times, one file",
                  paused && topic.takes.count == 7 && recorder.lastSaved?.report?.pauseCount == 5)
            check("Record made a new take and kept the old ones",
                  topic.takes.last?.fileName == "01-hook_take-03.mov" && topic.takes.allSatisfy { exists(takeFile($0)) })

            let moved = await recordTake(goToNext: true)
            check("H8 stop and go to next section", moved && library.selectedSection?.title == "Problem")
        }

        /// H7: Retake replaces the take you recorded last, and never costs you a good one.
        private mutating func retakes() async {
            guard let section = library.selectedSection else { return check("H7 set up", false) }
            func takes() -> [Take] { topic.takes(for: section.id) }
            func video(_ take: Take) -> Data? { takeFile(take).flatMap { try? Data(contentsOf: $0) } }
            func inTrash(_ name: String) -> Bool { exists(folder.appending(path: "Trash/\(name)")) }

            let before = takes()
            let last = before[before.count - 1]
            let oldVideo = video(last)
            library.setBestTake(last.id, for: section.id)

            recorder.retake()
            await waitFor { app.capture.phase == .recording }
            check("H7 the old take stays while you record again",
                  recorder.retakingTakeID == last.id && video(last) == oldVideo)
            await wait(1.4)
            recorder.stop()
            await waitFor { !recorder.isBusy }
            check("H7 Retake replaces the take: same number, name and best mark",
                  takes().map(\.id) == before.map(\.id) && takes().last?.fileName == last.fileName
                  && takes().last?.number == last.number && topic.bestTake(for: section.id)?.id == last.id
                  && video(last) != nil && video(last) != oldVideo, "\(takes().count) takes")
            check("H7 the old video is in the Trash", inTrash(last.fileName)
                  && recorder.lastSaved?.replacedOldVideo == true && recorder.lastSaved?.takeID == last.id)

            // Cancelled in the countdown: nothing changes.
            let newVideo = video(last)
            app.settings.value.countdownSeconds = 2
            recorder.retake()
            await waitFor { recorder.countdownRemaining != nil }
            check("H5 the timer is at zero during the countdown, not at the last take's time",
                  app.capture.recordedSeconds >= 1 && RecordingStatus(app: app).timeText == "00:00",
                  RecordingStatus(app: app).timeText)
            recorder.stop()
            await waitFor { !recorder.isBusy }
            app.settings.value.countdownSeconds = 0
            check("H7 cancelling a retake keeps the take", video(last) == newVideo && takes().count == before.count)

            // The camera is unplugged: both are kept.
            recorder.retake()
            await waitFor { app.capture.phase == .recording }
            await wait(0.4)
            (app.capture as? SimulatedCaptureService)?.loseDevice()
            await waitFor { !recorder.isBusy }
            check("H7 a retake that ends on its own never replaces the take",
                  video(last) == newVideo && takes().count == before.count + 1 && recorder.message != nil)
            if let extra = takes().last { library.discardTry(extra.id) }
            recorder.message = nil

            // Retake while a first try is running: it starts over in the same take.
            let count = takes().count
            recorder.start()
            await waitFor { app.capture.phase == .recording }
            await wait(0.4)
            recorder.retake()
            let restarted = await waitFor { recorder.retakingTakeID != nil && app.capture.phase == .recording }
            await wait(0.4)
            recorder.stop()
            await waitFor { !recorder.isBusy }
            check("H7 Retake while recording starts over, with one take at the end",
                  restarted && takes().count == count + 1 && takes().last?.number == last.number + 1
                  && takes().last.map { exists(takeFile($0)) } == true,
                  takes().map(\.fileName).joined(separator: ", "))

            // Starting over twice during a retake still keeps the earlier take until the end.
            guard let target = takes().last else { return }
            let kept = video(target)
            recorder.retake()
            await waitFor { app.capture.phase == .recording }
            await wait(0.4)
            app.settings.value.countdownSeconds = 2
            recorder.retake()
            await waitFor { recorder.countdownRemaining != nil }
            recorder.stop()
            await waitFor { !recorder.isBusy }
            app.settings.value.countdownSeconds = 0
            check("H7 giving up while starting over keeps the earlier take",
                  video(target) == kept && takes().count == count + 1)
            library.discardTry(target.id)
            check("H7 no numbers are skipped",
                  topic.section(section.id)?.nextTakeNumber == last.number + 1 && takes().map(\.id) == before.map(\.id))
            library.setBestTake(nil, for: section.id)
        }

        private mutating func takesAndExport() async {
            let sections = topic.activeSections
            for section in sections {
                library.setBestTake(topic.takes(for: section.id)[1].id, for: section.id)
            }
            check("I3 / B5 best takes picked", sections.allSatisfy { topic.state(of: $0.id) == .bestPicked })

            let hook = sections[0].id
            library.edit { $0.move(sectionID: sections[1].id, by: -1) }
            library.edit { $0.updateSection(hook) { $0.title = "Opening" } }
            check("Final test 3: renamed section keeps its takes", topic.takes(for: hook).count == 4)

            let export = await library.exportBestTakes()
            let names = export.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) }?.sorted() ?? []
            check("Final test 2: export numbers follow the new order",
                  names == ["01-problem.mov", "02-opening.mov", "03-example.mov"], names.joined(separator: ", "))
            let second = await library.exportBestTakes()
            check("I8 a second export is a new folder", second?.lastPathComponent == "export-02" && exists(export))

            let victim = topic.takes(for: hook)[0]
            let victimFile = takeFile(victim)
            library.deleteTake(victim)
            check("I4 deleting moves the file to the Trash", !exists(victimFile)
                && exists(folder.appending(path: "Trash/\(victim.fileName)")) && topic.takes(for: hook).count == 3)
        }

        private mutating func renameAndTrim() async {
            guard let section = library.selectedSection else { return check("Rename and trim set up", false) }
            let first = topic.takes(for: section.id)[0]
            library.renameTake(first, to: "Calm intro")
            let renamed = topic.takes.first { $0.id == first.id }
            check("Rename a take renames its file", renamed?.displayName == "Calm intro"
                  && renamed?.fileName == "Calm intro.mov" && exists(renamed.flatMap(takeFile))
                  && !exists(library.current?.takesFolder.appending(path: first.fileName)))

            // A longer take to trim, written as a real video file.
            guard let long = await addTake(to: section.id, seconds: 4) else { return check("Trim set up", false) }
            trimSource = long

            var edit = ClipEdit(duration: long.details.durationSeconds ?? 0)
            edit.cut(at: 1)
            edit.cut(at: 3)
            edit.toggle(part: 1)
            library.setBestTake(long.id, for: section.id)
            let count = topic.takes.count
            let name = long.fileName
            let replaced = await library.replaceTake(long, keeping: edit.kept)
            let after = topic.takes.first { $0.id == long.id }
            let length = after?.details.durationSeconds ?? 0
            check("Cutting out the middle replaces the take's video",
                  replaced && abs(length - 2) < 0.2 && exists(after.flatMap(takeFile)),
                  "\(name), \(String(format: "%.2f", length)) s")
            check("The replaced take keeps its name, number and best mark",
                  topic.takes.count == count && after?.fileName == name && after?.number == long.number
                  && topic.bestTake(for: section.id)?.id == long.id)
            check("The old video is in the Trash", exists(folder.appending(path: "Trash/\(name)")))
            let leftovers = (try? FileManager.default.contentsOfDirectory(
                atPath: library.current?.takesFolder.path ?? ""
            ))?.filter { $0.hasPrefix(".edit-") }
            check("No half-made files are left", leftovers?.isEmpty == true)
            trimSource = after
        }

        private mutating func recoveryAndReopen() async {
            guard let section = library.selectedSection,
                  let reserved = try? library.reserveTake(sectionID: section.id, details: .init()),
                  (try? await SyntheticMovie.write(to: reserved.url, seconds: 0.5)) != nil,
                  let topicFolder = library.current?.folder
            else { return check("H11 set up an interrupted take", false) }

            library.close()
            await library.open(topicFolder)
            let recovered = topic.takes.first { $0.id == reserved.take.id }
            check("H11 an interrupted take is recovered on reopen", recovered?.status == .recovered && library.notice != nil)

            let before = library.topic
            guard let defaults = UserDefaults(suiteName: SelfTest.suiteName) else { return }
            let reopened = AppState(
                settings: SettingsModel(store: SettingsStore(defaults: defaults)),
                capture: SimulatedCaptureService(), hotkeys: PreviewHotkeyService(), system: app.system
            )
            await reopened.library.reopenLast()
            check("B4 reopening loses nothing",
                  reopened.library.topic?.sections == before?.sections && reopened.library.topic?.takes == before?.takes)
        }

        private mutating func windowsAndShortcuts() async {
            let windows = app.teleprompter
            library.selectedSectionID = topic.activeSections.first { $0.title == "Opening" }?.id
            windows.show()
            await wait(0.8)
            guard let panel = windows.panel, let screen = NSScreen.holding(panel.frame) else {
                return check("C1 teleprompter opens", false)
            }
            check("C1 notch mode touches the top of the screen", abs(panel.frame.maxY - screen.frame.maxY) < 1
                  || windows.hiddenTopHeight == 0, windows.placementSummary ?? "")
            check("C6 panel is above the menu bar and joins full-screen spaces",
                  panel.level == .statusBar && panel.collectionBehavior.contains(.fullScreenAuxiliary))

            let hotkeys = app.hotkeys
            await waitFor { !hotkeys.registeredActions.isEmpty }
            check("J macOS accepted all 11 shortcuts", hotkeys.registeredActions.count == ShortcutAction.allCases.count,
                  "\(hotkeys.registeredActions.count) registered")

            app.perform(.toggleClickThrough)
            check("C9 click-through locks", windows.isClickThrough && panel.ignoresMouseEvents)
            app.perform(.toggleClickThrough)
            check("C9 click-through unlocks", !windows.isClickThrough && !panel.ignoresMouseEvents)

            app.perform(.nextBullet)
            check("D1 / J4 next bullet moves the highlight", app.prompter.highlightedLine == 1)
            app.prompter.reset()
            await scrolling(panel)
            app.prompter.setMode(.moving)
            app.prompter.setSpeed(60)
            app.prompter.setStartDelay(1)
            app.perform(.toggleText)
            await wait(0.6)
            check("The first line waits before the text moves", app.prompter.isPlaying
                  && app.prompter.textOffset == 0 && app.prompter.secondsUntilMoving == 1)
            savePicture(panel, "teleprompter-waiting")
            await wait(1.4)
            let moved = app.prompter.textOffset
            check("D2 text scrolls on its own", moved > 15, "moved \(Int(moved)) points")
            app.perform(.toggleText)
            let stoppedAt = app.prompter.textOffset
            await wait(0.4)
            check("D4 / D6 pausing the text holds it", app.prompter.textOffset == stoppedAt)
            app.perform(.toggleText)
            await wait(0.3)
            check("Carrying on from the middle does not wait",
                  app.prompter.textOffset > stoppedAt && app.prompter.secondsUntilMoving == nil)
            app.perform(.toggleText)
            app.perform(.fasterText)
            check("D3 / J5 faster", app.prompter.speed == 65)

            app.settings.value.prompter.startsAfterCountdown = true
            app.prompter.moveText(to: 60)
            app.settings.value.countdownSeconds = 2
            recorder.start()
            await waitFor { recorder.countdownRemaining != nil }
            await wait(0.5)
            check("The first line is ready to read during the countdown",
                  app.prompter.textOffset == 0 && !app.prompter.isPlaying)
            savePicture(panel, "teleprompter-countdown")
            app.settings.value.countdownSeconds = 0
            await waitFor { app.capture.phase == .recording }
            let textStarted = await waitFor({ app.prompter.isPlaying }, timeout: 1)
            check("The first line waits when a take starts too", app.prompter.secondsUntilMoving == 1)
            recorder.togglePause()
            await waitFor { app.capture.phase == .paused }
            check("D5 text starts with the take, D6 pausing the recording leaves it moving",
                  textStarted && app.prompter.isPlaying)
            app.perform(.nextSection)
            check("J6 section is locked while recording", library.selectedSection?.title == "Opening")
            app.perform(.toggleRecording)
            await waitFor { !recorder.isBusy }
            check("J1 shortcut stops and saves, even while paused", topic.takes.last?.status == .complete)
            app.prompter.moveText(by: 12)
            app.prompter.setMode(.moving)
            app.prompter.moveText(by: 7)
            app.prompter.setMode(.still)
            let aligned = app.prompter.textOffset
            app.prompter.move(by: 0)
            check("Still mode lines the bullet up with the top", abs(app.prompter.textOffset - aligned) < 1)

            windows.setFreeMode(true)
            await wait(0.3)
            let target = CGPoint(x: screen.frame.minX + 120, y: screen.frame.minY + 160)
            windows.move(to: target)
            let saved = app.settings.value.prompterFrames[screen.stableKey]
            windows.hide()
            await wait(0.4)
            windows.show()
            await wait(0.5)
            check("C2 / C10 free position is remembered", saved != nil && panel.frame.origin == target,
                  NSStringFromRect(panel.frame))

            app.cameraPanel.show()
            await wait(0.5)
            app.cameraPanel.setShape(.circle)
            let circle = app.cameraPanel.panel?.frame ?? .zero
            check("E3 / K6 floating preview, circle is square", app.cameraPanel.isVisible && circle.width == circle.height)
            app.cameraPanel.setShape(.rounded)

            app.panelLink.setOn(true)
            let cameraBefore = app.cameraPanel.panel?.frame.origin ?? .zero
            windows.move(to: CGPoint(x: target.x + 60, y: target.y + 40))
            windows.onMove?()
            let cameraAfter = app.cameraPanel.panel?.frame.origin ?? .zero
            check("E4 locked preview moves with the teleprompter",
                  abs(cameraAfter.x - cameraBefore.x - 60) < 1 && abs(cameraAfter.y - cameraBefore.y - 40) < 1)
            app.panelLink.setOn(false)

            windows.backToNotch()
            await wait(0.5)
            check("C4 back to notch", !windows.isFreeMode && abs(panel.frame.midX - screen.frame.midX) < screen.frame.width / 2)
        }

        /// The mouse wheel and the scrollbar, with events made inside the app.
        private mutating func scrolling(_ panel: NSPanel) async {
            let prompter = app.prompter
            await wait(0.4)
            let limit = prompter.scrollLimit
            if let source = CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -30, wheel2: 0, wheel3: 0
            ), let event = NSEvent(cgEvent: source) {
                panel.contentView?.scrollWheel(with: event)
            }
            check("Scroll wheel moves the text", prompter.textOffset > 0 && prompter.textOffset <= limit,
                  "offset \(Int(prompter.textOffset)) of \(Int(limit))")
            prompter.moveText(to: 100_000)
            check("Scrolling stops at the end", prompter.textOffset == limit
                  && prompter.highlightedLine == prompter.lines.count - 1)
            prompter.reset()
            await wait(0.4)

            // Down the middle of the scrollbar, from its top to below its bottom.
            let size = panel.frame.size
            let x = size.width - Theme.Spacing.xl + Theme.Teleprompter.scrollbarWidth / 2
            let top = app.teleprompter.hiddenTopHeight + Theme.Spacing.s + 3
            let bottom = size.height - Theme.Teleprompter.controlsHeight - Theme.Spacing.s - 3
            let steps: [(NSEvent.EventType, CGFloat)] = [
                (.leftMouseDown, top), (.leftMouseDragged, (top + bottom) / 2),
                (.leftMouseDragged, bottom), (.leftMouseUp, bottom)
            ]
            let before = panel.frame.origin
            for (type, y) in steps {
                if let event = NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: size.height - y), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ) {
                    panel.sendEvent(event)
                }
                await wait(0.15)
            }
            check("Dragging the scrollbar moves the text to the end",
                  limit > 0 && abs(prompter.textOffset - limit) < 1 && panel.frame.origin == before,
                  "offset \(Int(prompter.textOffset)) of \(Int(limit))")
            prompter.reset()
        }

        private func savePicture(_ window: NSWindow, _ name: String) {
            if let view = window.contentView {
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "\(name).png"))
            }
        }

        /// Pictures of the app's own views, to check the layout.
        private mutating func pictures() async {
            library.selectedSectionID = topic.activeSections.first { $0.title == "Opening" }?.id
            app.teleprompter.show()
            app.cameraPanel.show()
            app.prompter.setStartDelay(PrompterSettings().startDelay)
            await wait(0.8)
            if let panel = app.teleprompter.panel, let view = panel.contentView {
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "teleprompter.png"))
                app.teleprompter.isHovering = true
                await wait(0.5)
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "teleprompter-hover.png"))
                app.teleprompter.isHovering = false
            }
            if let view = app.cameraPanel.panel?.contentView {
                app.cameraPanel.isHovering = true
                await wait(0.4)
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "camera-panel.png"))
            }
            app.cameraPanel.hide()
            app.teleprompter.hide()

            // More topics, so the list looks like yours.
            let store = TopicStore(root: app.settings.value.saveFolder)
            for name in ["Agents in production", "Vector search, simply"] { _ = try? store.createTopic(named: name) }
            library.refresh()

            guard let main = NSApp.windows.first(where: { !($0 is FloatingPanel) && $0.title == AppInfo.displayName })
            else { return check("Main window found for pictures", false) }
            library.notice = nil
            for (suffix, size) in [("", Theme.WindowSize.initial), ("-small", Theme.WindowSize.minimum)] {
                main.setContentSize(size)
                for screen in [AppScreen.home, .editor, .record] {
                    app.screen = screen
                    await wait(0.9)
                    if let view = main.contentView {
                        DebugLaunch.savePicture(of: view, to: folder.appending(path: "\(screen.rawValue)\(suffix).png"))
                    }
                }
            }
            // The states you use most, at the smallest window size.
            app.screen = .record
            await wait(0.6)
            app.settings.value.countdownSeconds = 3
            recorder.retake()
            await waitFor { recorder.countdownRemaining != nil }
            await wait(0.5)
            savePicture(main, "record-countdown-small")
            app.settings.value.countdownSeconds = 0
            await waitFor { app.capture.phase == .recording }
            await wait(1.2)
            savePicture(main, "record-retaking-small")
            recorder.stop()
            await waitFor { !recorder.isBusy }
            await wait(0.4)
            savePicture(main, "record-retaken-small")
            recorder.start()
            await waitFor { app.capture.phase == .recording }
            await wait(0.8)
            savePicture(main, "record-recording-small")
            recorder.togglePause()
            await waitFor { app.capture.phase == .paused }
            await wait(0.8)
            savePicture(main, "record-paused-small")

            app.teleprompter.show()
            await wait(0.5)
            app.prompter.setMode(.moving)
            app.teleprompter.isHovering = true
            await wait(0.6)
            if let view = app.teleprompter.panel?.contentView {
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "teleprompter-moving-paused.png"))
                app.teleprompter.panel?.setContentSize(CGSize(width: 340, height: view.bounds.height))
                await wait(0.6)
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "teleprompter-narrow.png"))
                let opacity = app.settings.value.prompter.backgroundOpacity
                app.settings.value.prompter.backgroundOpacity = 0.3
                await wait(0.6)
                DebugLaunch.savePicture(of: view, to: folder.appending(path: "teleprompter-see-through.png"))
                app.settings.value.prompter.backgroundOpacity = opacity
            }
            app.teleprompter.isHovering = false
            app.prompter.setMode(.still)
            app.teleprompter.hide()
            recorder.stop()
            await waitFor { !recorder.isBusy }
            check("Stop and save works from paused", topic.takes.last?.status == .complete)

            if let take = trimSource, let stored = library.current {
                let url = stored.url(for: take)
                let model = TrimModel(url: url)
                let host = NSHostingView(rootView: TrimSheet(app: app, take: take, url: url, model: model))
                host.frame = CGRect(origin: .zero, size: Theme.Layout.trimSheet)
                let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.orderFront(nil)
                await wait(1.5)
                DebugLaunch.savePicture(of: host, to: folder.appending(path: "trim.png"))
                let length = model.edit.duration
                for place in [0.25, 0.45, 0.65, 0.85] {
                    model.seek(to: length * place)
                    model.cut()
                }
                model.seek(to: length * 0.75)
                model.toggleSelectedPart()
                model.seek(to: length * 0.35)
                model.toggleSelectedPart()
                await wait(0.6)
                check("Cuts and removed parts show on the trim screen",
                      model.edit.cuts.count == 4 && model.edit.kept.count == 3 && model.isSelectedPartRemoved)
                DebugLaunch.savePicture(of: host, to: folder.appending(path: "trim-cuts.png"))
                window.close()
            }

            app.prompter.setMode(.moving)
            for tab in SettingsView.Tab.allCases {
                await savePicture(
                    of: SettingsView(app: app, initialTab: tab), named: "settings-\(tab.rawValue)",
                    size: CGSize(width: Theme.Layout.settingsWidth, height: Theme.Layout.settingsHeight)
                )
            }
            let empty = AppState.preview()
            empty.settings.value.saveFolderPath = folder.appending(path: "Nothing here").path
            empty.settings.value.recentTopicPaths = []
            await savePicture(
                of: RootView(app: empty), named: "home-empty", size: Theme.WindowSize.minimum
            )
            for tab in RecordInspector.Tab.allCases {
                await savePicture(
                    of: RecordInspector(app: app, tab: .constant(tab))
                        .foregroundStyle(Theme.Palette.textPrimary)
                        .background(Theme.Palette.background),
                    named: "inspector-\(tab.rawValue)", size: CGSize(width: Theme.Layout.inspectorWidth, height: 900)
                )
            }
        }

        private func savePicture(of view: some View, named name: String, size: CGSize) async {
            let host = NSHostingView(rootView: view.preferredColorScheme(.light))
            host.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = host
            window.orderFront(nil)
            await wait(0.6)
            DebugLaunch.savePicture(of: host, to: folder.appending(path: "\(name).png"))
            window.close()
        }
    }
}

/// Like the real one, except that the Trash is a folder inside the self-test folder.
struct SelfTestSystemService: SystemServicing {
    let trash: URL
    private let real = MacSystemService()

    func freeSpaceBytes(at folder: URL) -> Int64? { real.freeSpaceBytes(at: folder) }
    func revealInFinder(_ url: URL) {}
    func moveToTrash(_ url: URL) throws {
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        // Like the real Trash, it never fails because a file with that name is already there.
        let existing = try FileManager.default.contentsOfDirectory(atPath: trash.path)
        let name = FileNaming.unused(url.lastPathComponent, separator: " ", among: existing)
        try FileManager.default.moveItem(at: url, to: trash.appending(path: name))
    }
    func chooseFolder(startingAt url: URL) -> URL? { nil }
    func openPrivacySettings(_ pane: PrivacyPane) {}
    func isSystemShortcut(_ shortcut: Shortcut) -> Bool { real.isSystemShortcut(shortcut) }
}
#endif
