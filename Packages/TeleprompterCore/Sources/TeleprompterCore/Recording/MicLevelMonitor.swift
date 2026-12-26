import Foundation

/// F3: decides when the microphone is very quiet or hitting the maximum.
/// It only looks at level numbers that macOS reports. It never touches the sound.
public struct MicLevelMonitor: Sendable {
    public enum Warning: Equatable, Sendable {
        case veryQuiet
        case tooLoud

        public var message: String {
            switch self {
            case .veryQuiet: "Your voice is very quiet. Move closer to the microphone or raise its input volume."
            case .tooLoud: "The sound is hitting the maximum. Move back or lower the input volume."
            }
        }
    }

    /// Decibels below full scale. 0 is the maximum.
    private static let loudPeak: Float = -1
    private static let quietPeak: Float = -35
    private static let quietWindow = 5.0
    private static let loudHold = 3.0

    private var peaks: [(time: Double, level: Float)] = []
    private var firstTime: Double?
    private var lastLoud: Double?

    public init() {}

    public mutating func add(peak: Float, at time: Double) -> Warning? {
        if firstTime == nil { firstTime = time }
        peaks.append((time, peak))
        peaks.removeAll { time - $0.time > Self.quietWindow }
        if peak >= Self.loudPeak { lastLoud = time }

        if let lastLoud, time - lastLoud <= Self.loudHold { return .tooLoud }
        let hasListenedLongEnough = time - (firstTime ?? time) >= Self.quietWindow
        let loudest = peaks.map(\.level).max() ?? -160
        return hasListenedLongEnough && loudest < Self.quietPeak ? .veryQuiet : nil
    }
}
