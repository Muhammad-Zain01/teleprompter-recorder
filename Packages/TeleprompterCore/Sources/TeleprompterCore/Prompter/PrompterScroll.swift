import Foundation

/// D2–D4: the movement of scrolling text. Distances are in points.
public struct PrompterScroll: Equatable, Sendable {
    public private(set) var offset: Double = 0
    public private(set) var isPlaying = false
    /// Seconds left before the text moves, so you can read the first line.
    public private(set) var delayLeft: Double = 0

    public init() {}

    /// Playing, but still holding the first line.
    public var isWaiting: Bool { isPlaying && delayLeft > 0 }

    /// `startDelay` only counts at the top. Carrying on from the middle moves at once.
    public mutating func play(limit: Double, startDelay: Double = 0) {
        // At the end, "play" starts again from the top.
        if limit > 0, offset >= limit { offset = 0 }
        delayLeft = offset < 1 ? max(startDelay, 0) : 0
        isPlaying = true
    }

    public mutating func pause() {
        isPlaying = false
        delayLeft = 0
    }

    public mutating func restart() {
        offset = 0
    }

    /// Moves on by `seconds` at `speed` points per second, and stops at the end.
    public mutating func advance(seconds: Double, speed: Double, limit: Double) {
        guard isPlaying else { return }
        let seconds = max(seconds, 0)
        let waited = min(delayLeft, seconds)
        delayLeft -= waited
        guard delayLeft <= 0 else { return }
        offset = min(offset + (seconds - waited) * speed, max(limit, 0))
        if offset >= limit { isPlaying = false }
    }

    public mutating func move(to newOffset: Double, limit: Double) {
        offset = min(max(newOffset, 0), max(limit, 0))
    }

    /// The bullet at or just above the top of the view.
    public static func bulletIndex(at offset: Double, tops: [Double]) -> Int {
        max((tops.lastIndex { $0 <= offset + 1 }) ?? 0, 0)
    }
}
