/// Sizes for the teleprompter's scrollbar. `limit` is how far the text can move.
public struct ScrollbarGeometry: Equatable, Sendable {
    public let track: Double
    public let thumb: Double
    public let limit: Double

    public init(track: Double, limit: Double, minimumThumb: Double) {
        let track = max(track, 0)
        let limit = max(limit, 0)
        let share = track + limit > 0 ? track / (track + limit) : 1
        self.track = track
        self.limit = limit
        thumb = min(max(track * share, minimumThumb), track)
    }

    private var travel: Double { track - thumb }

    /// Where the thumb starts when the text has moved by `offset`.
    public func thumbStart(at offset: Double) -> Double {
        limit > 0 ? min(max(offset / limit, 0), 1) * travel : 0
    }

    /// How far the text has moved when the thumb starts at `start`.
    public func offset(forThumbStart start: Double) -> Double {
        travel > 0 ? min(max(start / travel, 0), 1) * limit : 0
    }

    /// Where in the thumb you took hold. Pressing the empty track takes its middle.
    public func grab(at position: Double, offset: Double) -> Double {
        let start = thumbStart(at: offset)
        return position >= start && position <= start + thumb ? position - start : thumb / 2
    }
}
