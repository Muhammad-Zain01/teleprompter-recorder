import Foundation

/// Works out whether a pause or resume really happened.
///
/// macOS can send a message when it pauses or resumes, but the app must never get stuck waiting
/// for it. So the recorder is also watched directly: its paused flag, and whether the recorded
/// length is growing.
public struct TransitionConfirmer: Sendable {
    public enum Proof: String, Equatable, Sendable {
        case pausedFlag = "the paused flag"
        case lengthStopped = "the recorded length stopped growing"
        case lengthGrew = "the recorded length is growing"
    }

    public enum Verdict: Equatable, Sendable {
        case waiting
        case confirmed(Proof)
        case timedOut
    }

    /// The flag can change before macOS has finished, so wait this long before trusting it.
    private static let flagDelay = 0.3
    private static let stillFor = 0.8
    private static let timeout = 4.0
    private static let tolerance = 0.02

    public let wantsPause: Bool
    private let startLength: Double
    private var lastLength: Double
    private var lastChange = 0.0

    public init(wantsPause: Bool, recordedSeconds: Double) {
        self.wantsPause = wantsPause
        self.startLength = recordedSeconds
        self.lastLength = recordedSeconds
    }

    /// `elapsed` is the number of seconds since the request.
    public mutating func check(pausedFlag: Bool, recordedSeconds: Double, elapsed: Double) -> Verdict {
        if abs(recordedSeconds - lastLength) > Self.tolerance {
            lastLength = recordedSeconds
            lastChange = elapsed
        }
        if wantsPause {
            if pausedFlag, elapsed >= Self.flagDelay { return .confirmed(.pausedFlag) }
            if elapsed - lastChange >= Self.stillFor, elapsed >= Self.stillFor { return .confirmed(.lengthStopped) }
        } else if recordedSeconds > startLength + Self.tolerance {
            // A growing length is the real proof, whatever the flag says.
            return .confirmed(.lengthGrew)
        }
        return elapsed >= Self.timeout ? .timedOut : .waiting
    }
}
