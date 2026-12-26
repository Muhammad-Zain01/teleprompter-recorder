/// A stretch of a video, in seconds.
public struct TimeSpan: Equatable, Sendable {
    public let start: Double
    public let end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }

    public var length: Double { end - start }
}

/// What you keep from a take: you can trim both ends, cut it into parts and remove parts.
public struct ClipEdit: Equatable, Sendable {
    public struct Part: Equatable, Sendable {
        public let span: TimeSpan
        public let isRemoved: Bool
    }

    /// Cuts are never closer together than this.
    public static let minimumPart = 0.2

    /// The two ends, set with the handles.
    public private(set) var ends: TrimRange
    /// Where you cut, in order.
    public private(set) var cuts: [Double] = []
    /// One answer for each part. There is always one more part than there are cuts.
    private var removed = [false]

    public init(duration: Double) {
        ends = TrimRange(duration: duration)
    }

    public var duration: Double { ends.duration }

    public var parts: [Part] {
        let edges = [0] + cuts + [duration]
        return removed.indices.map {
            Part(span: TimeSpan(start: edges[$0], end: edges[$0 + 1]), isRemoved: removed[$0])
        }
    }

    public func partIndex(at time: Double) -> Int {
        // The small allowance means a time right on a cut belongs to the part after it.
        cuts.filter { $0 <= time + 0.001 }.count
    }

    /// The stretches that will be in the saved video, in order.
    public var kept: [TimeSpan] {
        var spans: [TimeSpan] = []
        for part in parts where !part.isRemoved {
            let start = max(part.span.start, ends.start)
            let end = min(part.span.end, ends.end)
            guard end - start > 0.01 else { continue }
            if let last = spans.last, start - last.end < 0.001 {
                spans[spans.count - 1] = TimeSpan(start: last.start, end: end)
            } else {
                spans.append(TimeSpan(start: start, end: end))
            }
        }
        return spans
    }

    public var keptLength: Double { kept.reduce(0) { $0 + $1.length } }

    /// Saving would give the same video. A cut changes nothing until you remove a part.
    public var isUnchanged: Bool {
        guard duration > 0 else { return true }
        guard kept.count == 1, let only = kept.first else { return false }
        return only.start < 0.01 && only.end > duration - 0.01
    }

    private var hasEnough: Bool {
        keptLength >= min(TrimRange.minimumLength, duration) - 0.001
    }

    // MARK: - Cutting

    public func canCut(at time: Double) -> Bool {
        guard time > ends.start, time < ends.end else { return false }
        let part = parts[partIndex(at: time)].span
        let room = Self.minimumPart - 0.001
        return time - part.start >= room && part.end - time >= room
    }

    public mutating func cut(at time: Double) {
        guard canCut(at: time) else { return }
        let index = partIndex(at: time)
        cuts.insert(time, at: index)
        removed.insert(removed[index], at: index)
    }

    // MARK: - Removing parts

    /// A removed part can always come back. You can't remove everything.
    public func canToggle(part index: Int) -> Bool {
        guard removed.indices.contains(index) else { return false }
        if removed[index] { return true }
        var copy = self
        copy.removed[index] = true
        return copy.hasEnough
    }

    public mutating func toggle(part index: Int) {
        guard canToggle(part: index) else { return }
        removed[index].toggle()
    }

    // MARK: - Ends

    public mutating func setStart(_ seconds: Double) {
        var copy = self
        copy.ends.setStart(seconds)
        if copy.hasEnough { self = copy }
    }

    public mutating func setEnd(_ seconds: Double) {
        var copy = self
        copy.ends.setEnd(seconds)
        if copy.hasEnough { self = copy }
    }

    // MARK: - Playing

    /// `time` if it is kept, otherwise where the next kept stretch starts. `nil` after the last.
    public func nextKeptTime(from time: Double) -> Double? {
        kept.first { time < $0.end - 0.001 }.map { max(time, $0.start) }
    }
}
