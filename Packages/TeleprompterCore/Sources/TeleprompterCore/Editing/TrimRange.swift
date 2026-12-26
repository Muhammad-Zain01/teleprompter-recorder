import Foundation

/// The part of a take to keep when you trim it. Times are in seconds.
public struct TrimRange: Equatable, Sendable {
    /// A trimmed take is never shorter than this, unless the whole take is.
    public static let minimumLength = 0.5

    public let duration: Double
    public private(set) var start: Double
    public private(set) var end: Double

    public init(duration: Double) {
        self.duration = max(duration, 0)
        start = 0
        end = max(duration, 0)
    }

    private var minimum: Double { min(Self.minimumLength, duration) }

    public var length: Double { end - start }

    /// Nothing would be cut.
    public var isWholeTake: Bool {
        start < 0.01 && end > duration - 0.01
    }

    public mutating func setStart(_ seconds: Double) {
        start = min(max(seconds, 0), end - minimum)
    }

    public mutating func setEnd(_ seconds: Double) {
        end = max(min(seconds, duration), start + minimum)
    }

    /// `1:05.3`
    public static func label(_ seconds: Double) -> String {
        let tenths = Int((max(seconds, 0) * 10).rounded())
        let minutes = tenths / 600
        let rest = Double(tenths % 600) / 10
        return String(format: "%d:%04.1f", minutes, rest)
    }
}
