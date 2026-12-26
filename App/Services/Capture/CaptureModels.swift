import Foundation
import TeleprompterCore

nonisolated struct CaptureDeviceInfo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isBuiltIn: Bool
}

/// A resolution and frame rate that the camera says it supports (E6).
nonisolated struct VideoFormatChoice: Identifiable, Hashable, Sendable {
    static let automaticID = "automatic"
    static let preferredID = "1920x1080@30"

    /// Position in the camera's own list of formats.
    let formatIndex: Int
    let width: Int
    let height: Int
    let frameRate: Double

    var id: String { "\(width)x\(height)@\(Int(frameRate.rounded()))" }
    var label: String { "\(width) × \(height) · \(Int(frameRate.rounded())) fps" }
}

/// What the capture engine tells the app.
nonisolated enum CaptureEvent: Sendable {
    case started
    case paused
    case resumed
    /// `problem` is `nil` after a normal stop. `fileWasSaved` can be true even with a problem.
    case finished(URL, problem: String?, fileWasSaved: Bool)
    case sessionProblem(String)
}

nonisolated struct RecorderSample: Sendable {
    let recordedSeconds: Double
    let isPaused: Bool
    /// Decibels below the maximum, or `nil` if there is no microphone.
    let averageLevel: Float?
    let peakLevel: Float?
}

/// Why the camera is switched on. It turns off when nobody needs it.
enum PreviewUser: Hashable {
    case recordScreen, floatingPreview, recorder
}

/// F2: the level meter. Both values run from 0 (silent) to 1 (maximum).
struct MicLevel: Equatable {
    var average: Double
    var peak: Double

    init(averageDecibels: Float, peakDecibels: Float) {
        average = Self.position(averageDecibels)
        peak = Self.position(peakDecibels)
    }

    private static func position(_ decibels: Float) -> Double {
        min(max(Double(decibels + 60) / 60, 0), 1)
    }
}

/// F4
enum MicTestState: Equatable {
    case idle
    case recording(secondsLeft: Int)
    case playing
}

/// How a recording ended.
struct RecordingOutcome {
    let url: URL
    /// `nil` after a normal stop.
    let problem: String?
    let fileWasSaved: Bool
    let neverStarted: Bool
    let pauseCount: Int
}

/// The result of one recording: what we asked for and what was really saved.
struct RecordingReport: Equatable {
    let url: URL
    let movie: MovieReport
    /// `nil` when an older file is checked, because the request is not known.
    var requestedFormat: String?
    var requestedLosslessAudio: Bool?
    var pauseCount: Int?
}

nonisolated enum CaptureError: LocalizedError {
    case deviceUnavailable(String)
    case cannotUseDevice(String)
    case formatNotSupported

    var errorDescription: String? {
        switch self {
        case let .deviceUnavailable(kind): "The \(kind) you picked is not available."
        case let .cannotUseDevice(name): "macOS would not let the app use “\(name)”."
        case .formatNotSupported: "The camera no longer supports that resolution and frame rate."
        }
    }
}
