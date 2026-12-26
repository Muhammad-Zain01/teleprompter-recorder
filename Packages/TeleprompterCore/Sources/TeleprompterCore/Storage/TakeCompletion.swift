import Foundation

/// Decides what to record about a take once its recording has ended, or after a crash (H11).
public enum TakeCompletion {
    public enum Result: Equatable, Sendable {
        /// Keep the take with this status.
        case keep(Take.Status, Take.Details)
        /// No file was ever created, so there is nothing to list. The take number stays used.
        case nothingRecorded
    }

    /// `endedNormally` is false after a crash, an error or an unplugged device.
    public static func result(
        file: URL, endedNormally: Bool, details: Take.Details
    ) async -> Result {
        guard FileManager.default.fileExists(atPath: file.path) else { return .nothingRecorded }

        guard let movie = try? await MovieInspector.inspect(file),
              movie.isPlayable, movie.durationSeconds > 0, movie.videoTrackCount > 0
        else {
            // The file is kept, even if it can't be played.
            return .keep(.failed, details)
        }
        var details = details
        details.durationSeconds = movie.durationSeconds
        details.width = movie.width
        details.height = movie.height
        details.frameRate = movie.frameRate
        return .keep(endedNormally ? .complete : .recovered, details)
    }

    /// Settles every take that was still recording when the app last stopped.
    public static func recoverInterrupted(_ stored: StoredTopic) async -> (stored: StoredTopic, recovered: [Take]) {
        var updated = stored
        var recovered: [Take] = []
        for take in stored.topic.takes where take.status == .recording {
            switch await result(file: stored.url(for: take), endedNormally: false, details: take.details) {
            case let .keep(status, details):
                updated.topic.updateTake(take.id) {
                    $0.status = status
                    $0.details = details
                    $0.isMissing = false
                }
            case .nothingRecorded:
                updated.topic.updateTake(take.id) {
                    $0.status = .failed
                    $0.isMissing = true
                }
            }
            if let settled = updated.topic.takes.first(where: { $0.id == take.id }) { recovered.append(settled) }
        }
        return (updated, recovered)
    }
}
