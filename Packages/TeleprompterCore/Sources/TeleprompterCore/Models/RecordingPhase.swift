import Foundation

/// The one source of truth for what the recorder is doing.
///
/// "pausing" and "resuming" mean we asked macOS and are waiting for it to confirm.
public enum RecordingPhase: Equatable, Sendable {
    case idle
    case starting
    case recording
    case pausing
    case paused
    case resuming
    case saving

    public enum Event: Sendable {
        case startRequested
        case started
        case pauseRequested
        case paused
        case resumeRequested
        case resumed
        /// macOS did not pause, so the recording is still running.
        case pauseFailed
        /// macOS did not resume, so the recording is still paused.
        case resumeFailed
        case stopRequested
        /// The file is closed. This can happen at any time, for example if a device is unplugged.
        case finished
    }

    public var canStart: Bool { self == .idle }
    public var canPause: Bool { self == .recording }
    public var canResume: Bool { self == .paused }

    public var canStop: Bool {
        switch self {
        case .recording, .pausing, .paused, .resuming: true
        case .idle, .starting, .saving: false
        }
    }

    /// G2: camera and microphone cannot change unless nothing is being recorded.
    public var locksDevices: Bool { self != .idle }

    /// Moves to the next phase. Returns `false`, and changes nothing, if the event makes no sense now.
    @discardableResult
    public mutating func apply(_ event: Event) -> Bool {
        let next: RecordingPhase? = switch (self, event) {
        case (.idle, .startRequested): .starting
        case (.starting, .started): .recording
        case (.recording, .pauseRequested): .pausing
        case (.pausing, .paused): .paused
        case (.paused, .resumeRequested): .resuming
        case (.resuming, .resumed): .recording
        case (.pausing, .pauseFailed): .recording
        case (.resuming, .resumeFailed): .paused
        case (_, .stopRequested) where canStop: .saving
        case (_, .finished) where self != .idle: .idle
        default: nil
        }
        guard let next else { return false }
        self = next
        return true
    }
}
