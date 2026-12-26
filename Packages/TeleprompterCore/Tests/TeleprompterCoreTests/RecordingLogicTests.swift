import Foundation
import Testing
@testable import TeleprompterCore

/// Feeds samples to the confirmer every 0.1 s and returns the first answer.
private func firstVerdict(
    wantsPause: Bool, flag: @escaping (Double) -> Bool, length: @escaping (Double) -> Double
) -> (TransitionConfirmer.Verdict, Double) {
    var confirmer = TransitionConfirmer(wantsPause: wantsPause, recordedSeconds: length(0))
    for tick in 1...60 {
        let time = Double(tick) / 10
        let verdict = confirmer.check(pausedFlag: flag(time), recordedSeconds: length(time), elapsed: time)
        if verdict != .waiting { return (verdict, time) }
    }
    return (.waiting, 6)
}

@Suite("Pause and resume never get stuck")
struct TransitionConfirmerTests {
    @Test("A pause is confirmed by the paused flag")
    func pauseByFlag() {
        let (verdict, time) = firstVerdict(wantsPause: true, flag: { _ in true }, length: { _ in 2 })
        #expect(verdict == .confirmed(.pausedFlag))
        #expect(time < 0.5)
    }

    @Test("A pause is confirmed even if the flag never changes, because the length stops")
    func pauseByLength() {
        let (verdict, _) = firstVerdict(wantsPause: true, flag: { _ in false }, length: { min(2 + $0, 2.2) })
        #expect(verdict == .confirmed(.lengthStopped))
    }

    @Test("If the recording keeps growing, the pause is reported as failed")
    func pauseFails() {
        let (verdict, _) = firstVerdict(wantsPause: true, flag: { _ in false }, length: { 2 + $0 })
        #expect(verdict == .timedOut)
    }

    @Test("A resume is confirmed when the length grows again")
    func resume() {
        let (verdict, _) = firstVerdict(wantsPause: false, flag: { _ in false }, length: { $0 > 0.5 ? 2 + $0 : 2 })
        #expect(verdict == .confirmed(.lengthGrew))
    }

    @Test("A growing length confirms a resume even if the paused flag is stale")
    func resumeWithStaleFlag() {
        let (verdict, _) = firstVerdict(wantsPause: false, flag: { _ in true }, length: { 2 + $0 })
        #expect(verdict == .confirmed(.lengthGrew))
    }

    @Test("A resume that records nothing is reported as failed")
    func resumeFails() {
        let (verdict, _) = firstVerdict(wantsPause: false, flag: { _ in false }, length: { _ in 2 })
        #expect(verdict == .timedOut)
    }

    @Test("A failed pause or resume goes back to the real state")
    func phases() {
        var phase = RecordingPhase.pausing
        phase.apply(.pauseFailed)
        #expect(phase == .recording)
        phase = .resuming
        phase.apply(.resumeFailed)
        #expect(phase == .paused)
        #expect(phase.canStop)
    }
}

@Suite("Disk space and microphone")
struct LimitTests {
    @Test("Disk space levels (H9)")
    func disk() {
        #expect(DiskSpacePolicy.level(freeBytes: 20_000_000_000) == .fine)
        #expect(DiskSpacePolicy.level(freeBytes: 4_000_000_000) == .low)
        #expect(DiskSpacePolicy.level(freeBytes: 1_500_000_000) == .tooLowToStart)
        #expect(DiskSpacePolicy.level(freeBytes: 500_000_000) == .mustStop)
    }

    @Test("Quiet is only reported after listening for a while (F3)")
    func quiet() {
        var monitor = MicLevelMonitor()
        let early = monitor.add(peak: -60, at: 0)
        let later = monitor.add(peak: -60, at: 5.1)
        let speaking = monitor.add(peak: -12, at: 5.2)
        #expect(early == nil)
        #expect(later == .veryQuiet)
        #expect(speaking == nil)
    }

    @Test("A loud peak is held for a moment")
    func loud() {
        var monitor = MicLevelMonitor()
        let hit = monitor.add(peak: 0, at: 0)
        let held = monitor.add(peak: -20, at: 2)
        let gone = monitor.add(peak: -20, at: 3.5)
        #expect(hit == .tooLoud)
        #expect(held == .tooLoud)
        #expect(gone == nil)
    }
}

@Suite("Teleprompter movement and panels")
struct PrompterTests {
    @Test("Text moves by speed, stops at the end and restarts (D2–D4)")
    func scrolling() {
        var scroll = PrompterScroll()
        scroll.advance(seconds: 1, speed: 40, limit: 100)
        #expect(scroll.offset == 0)

        scroll.play(limit: 100)
        scroll.advance(seconds: 1, speed: 40, limit: 100)
        #expect(scroll.offset == 40)
        scroll.pause()
        scroll.advance(seconds: 1, speed: 40, limit: 100)
        #expect(scroll.offset == 40)

        scroll.play(limit: 100)
        scroll.advance(seconds: 10, speed: 40, limit: 100)
        #expect(scroll.offset == 100)
        #expect(!scroll.isPlaying)
        scroll.play(limit: 100)
        #expect(scroll.offset == 0)
    }

    @Test("The first line stays still for the start delay, then the text moves")
    func startDelay() {
        var scroll = PrompterScroll()
        scroll.play(limit: 100, startDelay: 2)
        scroll.advance(seconds: 1.5, speed: 40, limit: 100)
        #expect(scroll.offset == 0)
        #expect(scroll.isWaiting && scroll.isPlaying)
        #expect(scroll.delayLeft == 0.5)

        // Half a second is left, so only the other half moves the text.
        scroll.advance(seconds: 1, speed: 40, limit: 100)
        #expect(scroll.offset == 20)
        #expect(!scroll.isWaiting && scroll.isPlaying)

        // Carrying on from the middle does not wait again.
        scroll.pause()
        scroll.play(limit: 100, startDelay: 2)
        #expect(!scroll.isWaiting)
        scroll.advance(seconds: 1, speed: 40, limit: 100)
        #expect(scroll.offset == 60)
    }

    @Test("Pausing during the start delay, and starting again from the top, wait the full time")
    func startDelayRestarts() {
        var scroll = PrompterScroll()
        scroll.play(limit: 100, startDelay: 2)
        scroll.advance(seconds: 1.5, speed: 40, limit: 100)
        scroll.pause()
        #expect(!scroll.isWaiting && scroll.delayLeft == 0)
        scroll.play(limit: 100, startDelay: 2)
        #expect(scroll.delayLeft == 2)

        // From the end, "play" goes back to the top, so it waits there too.
        scroll.move(to: 100, limit: 100)
        scroll.play(limit: 100, startDelay: 2)
        #expect(scroll.offset == 0 && scroll.isWaiting)
    }

    @Test("The current bullet follows the scroll position")
    func bulletIndex() {
        let tops = [0.0, 40, 90]
        #expect(PrompterScroll.bulletIndex(at: 0, tops: tops) == 0)
        #expect(PrompterScroll.bulletIndex(at: 60, tops: tops) == 1)
        #expect(PrompterScroll.bulletIndex(at: 500, tops: tops) == 2)
        #expect(PrompterScroll.bulletIndex(at: 5, tops: []) == 0)
    }

    @Test("A saved panel place follows its screen and stays visible (C10, C11)")
    func savedFrame() {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let moved = CGRect(x: 1920, y: 98, width: 1512, height: 982)
        let saved = SavedPanelFrame(CGRect(x: 100, y: 780, width: 500, height: 200), on: screen)

        #expect(saved.frame(on: screen) == CGRect(x: 100, y: 780, width: 500, height: 200))
        #expect(saved.frame(on: moved) == CGRect(x: 2020, y: 780, width: 500, height: 200))

        let small = CGRect(x: 0, y: 0, width: 400, height: 300)
        #expect(small.contains(saved.frame(on: small)))
    }

    @Test("Framing guides fit inside the picture (E7)")
    func guides() {
        let picture = CGRect(x: 0, y: 0, width: 1600, height: 900)
        let vertical = FramingGeometry.fit(aspect: 9.0 / 16.0, in: picture)
        #expect(vertical.height == 900)
        #expect(abs(vertical.width - 506.25) < 0.01)
        #expect(vertical.midX == 800)
        #expect(FramingGeometry.fit(aspect: 16.0 / 9.0, in: picture) == picture)
    }
}

@Suite("Shortcuts (J)")
struct ShortcutTests {
    @Test("Suggested shortcuts are all different and usable")
    func defaults() {
        let shortcuts = AppSettings().shortcuts
        #expect(Set(shortcuts.values).count == ShortcutAction.allCases.count)
        #expect(shortcuts.values.filter { !$0.isUsable }.isEmpty)
        #expect(shortcuts[.toggleRecording]?.label == "⌃⌥⌘R")
        #expect(ShortcutAction.toggleText.originalShortcut.label == "⌥⌘Space")
    }

    @Test("Duplicates and common clashes are found")
    func clashes() {
        var settings = AppSettings()
        settings.customShortcuts[ShortcutAction.fasterText.rawValue] = ShortcutAction.toggleRecording.suggestedShortcut
        #expect(ShortcutRules.duplicates(of: .toggleRecording, in: settings.shortcuts) == [.fasterText])
        #expect(ShortcutRules.commonClash(for: ShortcutAction.nextBullet.originalShortcut) != nil)
        #expect(ShortcutRules.commonClash(for: ShortcutAction.nextBullet.suggestedShortcut) == nil)
        #expect(!Shortcut(keyCode: 15, modifiers: Shortcut.shift).isUsable)
    }
}

@Suite("Finishing and recovering takes (H11)")
struct TakeCompletionTests {
    @Test("A take that was recording at a crash is recovered if its video plays")
    func recovery() async throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        let good = try temp.store.reserveTake(in: stored, sectionID: hook.id)
        try await makeVideo(at: good.url)
        let broken = try temp.store.reserveTake(in: good.stored, sectionID: hook.id)
        try temp.write("not a video", to: broken.url)
        let empty = try temp.store.reserveTake(in: broken.stored, sectionID: hook.id)

        let result = await TakeCompletion.recoverInterrupted(empty.stored)

        #expect(result.recovered.map(\.status) == [.recovered, .failed, .failed])
        #expect(result.stored.topic.takes[0].details.durationSeconds != nil)
        #expect(result.stored.topic.takes[2].isMissing)
        #expect(try temp.read(broken.url) == "not a video")
    }

    @Test("A normal stop is complete, and no file means nothing to list")
    func completion() async throws {
        let temp = try TemporaryFolder()
        let url = temp.url.appending(path: "a.mov")
        let nothing = await TakeCompletion.result(file: url, endedNormally: true, details: .init())
        #expect(nothing == .nothingRecorded)

        try await makeVideo(at: url)
        guard case let .keep(status, details) = await TakeCompletion.result(
            file: url, endedNormally: true, details: .init(camera: "Camera")
        ) else { Issue.record("Expected the take to be kept"); return }
        #expect(status == .complete)
        #expect(details.camera == "Camera")
        #expect(details.width == 320)
    }

    @Test("Removing a take clears the best choice but never reuses its number")
    func removeTake() throws {
        let temp = try TemporaryFolder()
        var stored = try temp.store.createTopic(named: "Topic")
        let hook = stored.topic.addSection(title: "Hook")
        var result = try pretendRecording(stored, section: hook.id, in: temp, contents: "video")
        result.stored.topic.setBestTake(result.take.id, for: hook.id)

        result.stored.topic.removeTake(result.take.id)

        #expect(result.stored.topic.section(hook.id)?.bestTakeID == nil)
        #expect(result.stored.topic.section(hook.id)?.nextTakeNumber == 2)
        #expect(FileManager.default.fileExists(atPath: result.stored.url(for: result.take).path))
    }
}
