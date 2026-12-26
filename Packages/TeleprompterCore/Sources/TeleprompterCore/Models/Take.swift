import Foundation

/// One recording of one section. The video lives in the topic's `takes/` folder.
public struct Take: Codable, Identifiable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable {
        /// Saved before recording starts. Still set at launch means the app crashed.
        case recording
        case complete
        /// Saved after a crash or error, and the file can be played.
        case recovered
        /// No playable video came out. The file, if any, is kept.
        case failed
    }

    public let id: UUID
    public let sectionID: UUID
    public let number: Int
    /// File name only, never a path. It changes when you rename the take.
    public var fileName: String
    /// The name you gave it. `nil` shows "Take 3".
    public var name: String?
    public let titleAtRecording: String
    public let positionAtRecording: Int
    /// Changes when you retake it.
    public var createdAt: Date
    public var status: Status
    /// Set when the file is not on disk. It clears again if the file comes back.
    public var isMissing: Bool
    public var details: Details

    public struct Details: Codable, Equatable, Sendable {
        public var durationSeconds: Double?
        public var camera: String?
        public var microphone: String?
        public var width: Int?
        public var height: Int?
        public var frameRate: Double?

        public init(
            durationSeconds: Double? = nil,
            camera: String? = nil,
            microphone: String? = nil,
            width: Int? = nil,
            height: Int? = nil,
            frameRate: Double? = nil
        ) {
            self.durationSeconds = durationSeconds
            self.camera = camera
            self.microphone = microphone
            self.width = width
            self.height = height
            self.frameRate = frameRate
        }
    }

    public init(
        id: UUID = UUID(),
        sectionID: UUID,
        number: Int,
        fileName: String,
        titleAtRecording: String,
        positionAtRecording: Int,
        createdAt: Date = .now,
        status: Status = .recording,
        details: Details = Details()
    ) {
        self.id = id
        self.sectionID = sectionID
        self.number = number
        self.fileName = fileName
        self.titleAtRecording = titleAtRecording
        self.positionAtRecording = positionAtRecording
        self.createdAt = createdAt
        self.status = status
        self.isMissing = false
        self.details = details
    }

    public var displayName: String {
        name ?? "Take \(number)"
    }

    /// Can it be played, picked as best and exported?
    public var isUsable: Bool {
        !isMissing && (status == .complete || status == .recovered)
    }
}
