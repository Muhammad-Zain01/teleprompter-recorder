import Observation
import TeleprompterCore

/// What the teleprompter shows and how it moves (D1–D6).
/// Pausing the text here never pauses the recording (D6).
@Observable
final class PrompterController {
    private(set) var scroll = PrompterScroll()
    private var currentLine = 0
    /// Still mode: how far you have scrolled past the start of the current bullet.
    private var inset = 0.0
    /// Counts jumps made with buttons, so the view animates those and not your scrolling.
    private(set) var jumpCount = 0
    /// Where each bullet starts, measured by the view.
    private var tops: [Int: Double] = [:]
    private var textHeight = 0.0
    private var visibleHeight = 0.0
    /// Moving text waits while you hold the scrollbar.
    @ObservationIgnored private var isHeld = false

    private let library: TopicLibrary
    private let settings: SettingsModel
    @ObservationIgnored private var scrollTask: Task<Void, Never>?

    init(library: TopicLibrary, settings: SettingsModel) {
        self.library = library
        self.settings = settings
    }

    private static let sampleLines = [
        "Open a topic to read its bullets here",
        "Each line in a section is one bullet",
        "Hover to see the controls"
    ]

    var title: String? { library.selectedSection?.title }

    var lines: [String] {
        guard library.current != nil else { return Self.sampleLines }
        let bullets = library.selectedSection.map { Outline.bullets(in: $0.body) } ?? []
        return bullets.isEmpty ? ["This section has no text yet"] : bullets
    }

    var mode: ScrollMode { settings.value.prompter.scrollMode }
    var speed: Double { settings.value.prompter.speed }
    var isPlaying: Bool { scroll.isPlaying }

    /// Whole seconds until the text starts to move. `nil` when it is not waiting.
    var secondsUntilMoving: Int? {
        scroll.isWaiting ? Int(scroll.delayLeft.rounded(.up)) : nil
    }

    private var knownTops: [Double] {
        lines.indices.compactMap { tops[$0] }
    }

    /// How far the text can move: until the last bullet reaches the top, or further if one
    /// long bullet still has words below the panel.
    var scrollLimit: Double { max(knownTops.last ?? 0, textHeight - visibleHeight, 0) }

    var highlightedLine: Int {
        switch mode {
        case .still: min(currentLine, lines.count - 1)
        case .moving: PrompterScroll.bulletIndex(at: scroll.offset, tops: knownTops)
        }
    }

    /// How far the text is moved up.
    var textOffset: Double {
        switch mode {
        case .still: (tops[highlightedLine] ?? 0) + inset
        case .moving: scroll.offset
        }
    }

    func setTop(_ top: Double, ofLine index: Int) {
        if tops[index] != top { tops[index] = top }
    }

    func setHeights(text: Double? = nil, visible: Double? = nil) {
        if let text, text != textHeight { textHeight = text }
        if let visible, visible != visibleHeight { visibleHeight = visible }
    }

    // MARK: - Scrolling by hand

    /// From the scrollbar, a mouse wheel or a trackpad. It works while text is moving too.
    func moveText(to offset: Double) {
        scroll.move(to: offset, limit: scrollLimit)
        currentLine = PrompterScroll.bulletIndex(at: scroll.offset, tops: knownTops)
        inset = scroll.offset - (tops[currentLine] ?? 0)
    }

    func moveText(by distance: Double) {
        moveText(to: textOffset + distance)
    }

    func holdText(_ isHeld: Bool) {
        self.isHeld = isHeld
    }

    // MARK: - Controls (D1, D4, J3–J5)

    /// Back to the top, with the text stopped. Used when the section changes or a take starts.
    func reset() {
        pause()
        currentLine = 0
        inset = 0
        isHeld = false
        jumpCount += 1
        scroll.restart()
    }

    /// Back to the top. Text that was moving starts again, after the start delay.
    func restart() {
        let wasPlaying = isPlaying
        reset()
        if wasPlaying { play() }
    }

    func move(by step: Int) {
        let target = min(max(highlightedLine + step, 0), lines.count - 1)
        currentLine = target
        inset = 0
        jumpCount += 1
        if let top = tops[target] { scroll.move(to: top, limit: scrollLimit) }
    }

    func setMode(_ mode: ScrollMode) {
        // Moving text carries on from where you are. A still bullet lines up with the top.
        let offset = mode == .still ? tops[highlightedLine] ?? 0 : textOffset
        pause()
        settings.value.prompter.scrollMode = mode
        moveText(to: offset)
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    /// Only scrolling text can play. At the top, the first line stays still for a moment.
    func play() {
        guard mode == .moving, !isPlaying else { return }
        scroll.play(limit: scrollLimit, startDelay: settings.value.prompter.startDelay)
        scrollTask?.cancel()
        scrollTask = Task { [weak self] in
            var previous = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, !Task.isCancelled, scroll.isPlaying else { return }
                let now = ContinuousClock.now
                if !isHeld {
                    scroll.advance(seconds: (now - previous) / .seconds(1), speed: speed, limit: scrollLimit)
                }
                previous = now
            }
        }
    }

    func pause() {
        scrollTask?.cancel()
        scroll.pause()
    }

    func setStartDelay(_ value: Double) {
        let range = PrompterSettings.startDelays
        settings.value.prompter.startDelay = min(max(value, range.lowerBound), range.upperBound)
    }

    /// D3: works while recording too.
    func setSpeed(_ value: Double) {
        let range = PrompterSettings.speeds
        settings.value.prompter.speed = min(max(value, range.lowerBound), range.upperBound)
    }

    func changeSpeed(steps: Int) {
        setSpeed(speed + Double(steps) * PrompterSettings.speedStep)
    }

    /// D5
    func recordingStarted() {
        reset()
        if settings.value.prompter.startsAfterCountdown { play() }
    }
}
